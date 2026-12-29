import Foundation
import FoundationModels

/// The cloud half of the brain: Google's Gemini (free tier, the key is entered in Ajustes and kept on this iPhone).
/// Apple Intelligence on the iPhone decides; when a question needs internet or more brains, it hands it to Gemini.
enum Gemini {
    private static let keyName = "jarvis.geminiKey"
    static var key: String {
        get { UserDefaults.standard.string(forKey: keyName) ?? "" }
        set { UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: keyName) }
    }
    static var configured: Bool { !key.isEmpty }
    static let model = "gemini-2.5-flash"

    struct Answer { let text: String; let sources: [(title: String, url: URL)] }

    enum Failure: LocalizedError {
        case noKey, http(Int, String)
        var errorDescription: String? {
            switch self {
            case .noKey: return "Falta la clave de Gemini en Ajustes."
            case .http(429, _): return "Se ha llegado al límite gratuito de Gemini por ahora."
            case .http(let c, let m): return "Gemini respondió \(c): \(m)"
            }
        }
    }

    /// Ask Gemini, with Google Search so answers about the outside world are current.
    static func ask(_ question: String, system: String? = nil, search: Bool = true) async throws -> Answer {
        guard configured else { throw Failure.noKey }
        var req = URLRequest(url: URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent")!)
        req.httpMethod = "POST"
        req.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.timeoutInterval = 60
        var body: [String: Any] = ["contents": [["role": "user", "parts": [["text": question]]]]]
        if let system { body["systemInstruction"] = ["parts": [["text": system]]] }
        if search { body["tools"] = [["google_search": [String: Any]()]] }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else {
            let msg = ((json["error"] as? [String: Any])?["message"] as? String) ?? "error"
            throw Failure.http(code, msg)
        }
        let cand = (json["candidates"] as? [[String: Any]])?.first ?? [:]
        let parts = ((cand["content"] as? [String: Any])?["parts"] as? [[String: Any]]) ?? []
        let text = parts.compactMap { ($0["thought"] as? Bool) == true ? nil : $0["text"] as? String }.joined().trimmingCharacters(in: .whitespacesAndNewlines)
        let chunks = ((cand["groundingMetadata"] as? [String: Any])?["groundingChunks"] as? [[String: Any]]) ?? []
        let sources: [(String, URL)] = chunks.compactMap { c in
            guard let web = c["web"] as? [String: Any], let u = web["uri"] as? String, let url = URL(string: u), url.scheme == "https" else { return nil }
            return ((web["title"] as? String) ?? "fuente", url)
        }
        return Answer(text: text.isEmpty ? "Sin respuesta." : text, sources: Array(sources.prefix(4)))
    }
}

/// Tool for the on-device model: hand a question to Gemini (internet, news, prices, long or difficult questions).
struct AskGeminiTool: Tool {
    let name = "preguntar_a_gemini"
    let description = "Pregunta a una IA en la nube con acceso a internet. Úsalo para noticias, tiempo, precios, datos actuales, cálculos o preguntas difíciles que no sepas responder."

    @Generable
    struct Arguments {
        @Guide(description: "La pregunta completa, con todo el contexto necesario")
        var pregunta: String
    }

    func call(arguments: Arguments) async throws -> String {
        guard Gemini.configured else {
            let q = arguments.pregunta.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            if let url = URL(string: "https://www.google.com/search?q=\(q)") {
                await Brain.shared.post(Card(title: "BUSCAR EN GOOGLE", lines: [arguments.pregunta, "Añada una clave de Gemini en Ajustes para que JARVIS lo responda él mismo."], buttons: [CardButton(label: "Abrir en Safari", url: url)]))
            }
            return "No tienes acceso a internet todavía: falta la clave de Gemini en Ajustes. Dejaste la búsqueda abierta en pantalla."
        }
        do {
            let a = try await Gemini.ask("Responde en español, en 4 frases como máximo, con datos concretos y fechas. " + arguments.pregunta)
            if !a.sources.isEmpty {
                await Brain.shared.post(Card(title: "FUENTES", lines: a.sources.map(\.title), buttons: a.sources.prefix(2).map { CardButton(label: String($0.title.prefix(18)), url: $0.url) }))
            }
            return a.text
        } catch {
            return "Gemini no pudo responder: \(error.localizedDescription)"
        }
    }
}
