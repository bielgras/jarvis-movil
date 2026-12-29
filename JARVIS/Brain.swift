import Foundation
import SwiftUI
import FoundationModels

struct CardButton: Identifiable {
    let id = UUID()
    let label: String
    var url: URL? = nil
    var action: (@MainActor () -> Void)? = nil

    init(label: String, url: URL) { self.label = label; self.url = url }
    init(label: String, action: @escaping @MainActor () -> Void) { self.label = label; self.action = action }
}

struct Card: Identifiable {
    let id = UUID()
    let title: String
    let lines: [String]
    var buttons: [CardButton] = []
}

enum ChatItem: Identifiable {
    case user(UUID, String)
    case jarvis(UUID, String)
    case card(Card)
    case note(UUID, String)

    var id: UUID {
        switch self {
        case .user(let id, _), .jarvis(let id, _), .note(let id, _): return id
        case .card(let c): return c.id
        }
    }
}

enum Mode: String {
    case idle = "EN ESPERA", listening = "ESCUCHANDO…", thinking = "PENSANDO…", speaking = "HABLANDO", offline = "SIN CEREBRO"
}

/// The brain: Apple Intelligence's on-device model, with JARVIS's tools. Free, private, works without internet.
@MainActor
final class Brain: ObservableObject {
    static let shared = Brain()

    @Published var items: [ChatItem] = []
    @Published var mode: Mode = .idle
    @Published var heard: String = ""          // live transcript under the reactor
    @Published var level: Double = 0           // microphone / voice level for the reactor
    @Published var speakReplies = UserDefaults.standard.object(forKey: "jarvis.speak") as? Bool ?? true {
        didSet { UserDefaults.standard.set(speakReplies, forKey: "jarvis.speak") }
    }

    private var session: LanguageModelSession?
    private var task: Task<Void, Never>?
    lazy var voice = Voice(brain: self)

    init() {
        items = [.note(UUID(), "Buenas, señor. Toque el reactor para hablar o escriba abajo.")]
        checkModel()
    }

    // MARK: availability

    @discardableResult
    func checkModel() -> Bool {
        switch SystemLanguageModel.default.availability {
        case .available:
            if mode == .offline { mode = .idle }
            return true
        case .unavailable(let reason):
            mode = .offline
            let why: String
            switch reason {
            case .appleIntelligenceNotEnabled: why = "Apple Intelligence está desactivado. Actívelo en Ajustes > Apple Intelligence y Siri."
            case .modelNotReady: why = "Apple Intelligence aún se está descargando. Déjelo enchufado y con wifi unos minutos."
            case .deviceNotEligible: why = "Este iPhone no tiene Apple Intelligence."
            @unknown default: why = "Apple Intelligence no está disponible ahora."
            }
            if !Gemini.configured { note(why) } else if mode == .offline { mode = .idle }
            return false
        }
    }

    // MARK: conversation

    private func instructions() -> String {
        let memories = MemoryStore.all().suffix(20).map { "- \($0.text)" }.joined(separator: "\n")
        return """
        Eres JARVIS, el asistente personal de su dueño, en su iPhone. Lo que dices se lee en voz alta.
        Sobre él: \(AboutStore.text)
        Lo que recuerdas:
        \(memories.isEmpty ? "(nada)" : memories)
        Cómo hablas: llámale señor. Formal, sereno, preciso. Una a tres frases cortas. Sin listas ni emojis.
        Usa una herramienta solo si hace falta; las herramientas muestran tarjetas en pantalla, tú di el titular.
        Calcula fechas desde la fecha que va al inicio de cada mensaje.
        Nunca envías mensajes: los dejas preparados y él los envía. Nunca inventes datos, eventos ni contactos.
        Para internet, noticias, tiempo, precios o preguntas difíciles usa preguntar_a_gemini y resume su respuesta.
        No puedes leer su correo ni su WhatsApp; si te lo pide, dilo y ofrece abrir la app.
        """
    }

    private func freshSession() -> LanguageModelSession {
        let s = LanguageModelSession(tools: jarvisTools(), instructions: instructions())
        session = s
        return s
    }

    func newConversation() {
        task?.cancel()
        voice.stopAll()
        session = nil
        items = [.note(UUID(), "Conversación nueva. La memoria sigue intacta.")]
        mode = checkModel() ? .idle : .offline
    }

    func post(_ card: Card) { items.append(.card(card)) }
    func note(_ text: String) { items.append(.note(UUID(), text)) }

    func ask(_ raw: String, spoken: Bool = false) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, mode != .thinking else { return }
        voice.stopSpeaking()
        let onDevice = checkModel()
        guard onDevice || Gemini.configured else { return }
        items.append(.user(UUID(), text))
        mode = .thinking
        heard = ""

        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "EEEE d 'de' MMMM 'de' yyyy, HH:mm (yyyy-MM-dd'T'HH:mm)"
        let prompt = "[\(f.string(from: Date()))]\n\(text)"

        task = Task {
            var answer = ""
            do {
                answer = onDevice ? try await respond(prompt) : try await cloud(prompt)
            } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
                // the on-device model has a small memory for one conversation: start a fresh one and try again
                session = nil
                note("Conversación larga: empiezo una nueva para seguir.")
                answer = (try? await respond(prompt)) ?? "No he podido responder, señor."
            } catch LanguageModelSession.GenerationError.guardrailViolation {
                answer = "Prefiero no responder a eso, señor."
            } catch is CancellationError {
                mode = .idle
                return
            } catch {
                // Apple Intelligence failed: let Gemini answer instead, if there is a key
                answer = (try? await cloud(prompt)) ?? "Algo falló: \(error.localizedDescription)"
            }
            if answer.isEmpty { answer = "Hecho, señor." }
            items.append(.jarvis(UUID(), answer))
            mode = .idle
            if speakReplies {
                await voice.speak(answer)
                if spoken && voice.handsFree { voice.listen(auto: true) }
            }
        }
    }

    private func respond(_ prompt: String) async throws -> String {
        let s = session ?? freshSession()
        let r = try await s.respond(to: prompt)
        return r.content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The whole question answered by Gemini, used when Apple Intelligence is unavailable or fails.
    private func cloud(_ prompt: String) async throws -> String {
        guard Gemini.configured else { throw Gemini.Failure.noKey }
        let a = try await Gemini.ask(prompt, system: instructions())
        if !a.sources.isEmpty { post(Card(title: "FUENTES", lines: a.sources.map(\.title), buttons: a.sources.prefix(2).map { CardButton(label: String($0.title.prefix(18)), url: $0.url) })) }
        return a.text
    }

    func memoryChanged() { session = nil }   // next turn reads the new memory
}
