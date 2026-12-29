import SwiftUI

extension Color {
    static let jvBg = Color(red: 0.01, green: 0.024, blue: 0.05)
    static let jvCyan = Color(red: 0.16, green: 0.85, blue: 1)
    static let jvIce = Color(red: 0.9, green: 0.98, blue: 1)
    static let jvText = Color(red: 0.75, green: 0.9, blue: 0.96)
    static let jvMuted = Color(red: 0.44, green: 0.62, blue: 0.7)
}

struct ContentView: View {
    @EnvironmentObject var brain: Brain
    @State private var text = ""
    @State private var showSettings = false
    @FocusState private var typing: Bool

    private let chips = [
        ("Resumen", "Dame el resumen del día: mi agenda de hoy y mis recordatorios pendientes."),
        ("Agenda", "¿Qué tengo en la agenda esta semana?"),
        ("Recordatorios", "¿Qué recordatorios tengo pendientes?"),
        ("Música", "Pon música"),
    ]

    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(red: 0.03, green: 0.1, blue: 0.17), .jvBg], center: .init(x: 0.5, y: 0.22), startRadius: 10, endRadius: 520)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                header
                reactor
                chipRow
                chat
                inputBar
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView().environmentObject(brain) }
        .onAppear { if UserDefaults.standard.string(forKey: "jarvis.about") == nil { showSettings = true } }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("JARVIS").font(.system(size: 22, weight: .bold, design: .monospaced)).kerning(4).foregroundStyle(Color.jvIce)
                    .shadow(color: .jvCyan.opacity(0.6), radius: 8)
                Text("Apple Intelligence · en el iPhone").font(.system(size: 12, design: .monospaced)).foregroundStyle(Color.jvMuted)
            }
            Spacer()
            TimelineView(.everyMinute) { tl in
                Text(tl.date, format: .dateTime.hour().minute()).font(.system(size: 20, weight: .semibold, design: .monospaced)).foregroundStyle(Color.jvIce)
            }
            Button { showSettings = true } label: {
                Image(systemName: "gearshape").font(.system(size: 20)).foregroundStyle(Color.jvCyan)
                    .frame(width: 44, height: 44).overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.jvCyan.opacity(0.3)))
            }
            .accessibilityLabel("Ajustes")
            .padding(.leading, 8)
        }
        .padding(.horizontal, 16).padding(.top, 6)
    }

    private var reactor: some View {
        VStack(spacing: 6) {
            Button { typing = false; brain.voice.toggle() } label: {
                ReactorView(mode: brain.mode, level: brain.level)
                    .frame(maxWidth: 300, maxHeight: 300)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Toca para hablar con JARVIS")
            Text(brain.heard.isEmpty ? brain.mode.rawValue : "«\(brain.heard.suffix(70))»")
                .font(.system(size: 13, design: .monospaced)).foregroundStyle(Color.jvCyan)
                .lineLimit(2).multilineTextAlignment(.center).padding(.horizontal, 24)
                .animation(.default, value: brain.heard)
        }
        .padding(.vertical, 8)
    }

    private var chipRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(chips, id: \.0) { chip in
                    Button(chip.0) { brain.ask(chip.1) }
                        .font(.system(size: 15)).foregroundStyle(Color.jvIce)
                        .padding(.horizontal, 14).frame(minHeight: 40)
                        .background(Capsule().fill(Color.jvCyan.opacity(0.08)))
                        .overlay(Capsule().stroke(Color.jvCyan.opacity(0.6)))
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 8)
    }

    private var chat: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(brain.items) { item in row(item).id(item.id) }
                    if brain.mode == .thinking {
                        HStack { ProgressView().tint(.jvCyan); Spacer() }.padding(.horizontal, 4).id("thinking")
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 6)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: brain.items.count) { withAnimation { proxy.scrollTo(brain.items.last?.id, anchor: .bottom) } }
        }
    }

    @ViewBuilder
    private func row(_ item: ChatItem) -> some View {
        switch item {
        case .user(_, let t):
            HStack { Spacer(minLength: 40); Text(t).foregroundStyle(Color.jvIce).padding(12).background(RoundedRectangle(cornerRadius: 14).fill(Color.jvCyan.opacity(0.16))) }
        case .jarvis(_, let t):
            HStack { Text(t).foregroundStyle(Color.jvText).padding(12).background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.4))).overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.jvCyan.opacity(0.28))); Spacer(minLength: 40) }
                .textSelection(.enabled)
        case .note(_, let t):
            Text(t).font(.system(size: 13, design: .monospaced)).foregroundStyle(Color.jvMuted).multilineTextAlignment(.center).frame(maxWidth: .infinity)
        case .card(let c):
            CardView(card: c)
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            Button { typing = false; brain.voice.toggle() } label: {
                Image(systemName: brain.mode == .listening ? "stop.fill" : "mic.fill").font(.system(size: 18))
                    .foregroundStyle(brain.mode == .listening ? .white : Color.jvIce)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(brain.mode == .listening ? Color.red : Color.jvCyan.opacity(0.12)))
                    .overlay(Circle().stroke(Color.jvCyan.opacity(0.6)))
            }
            .accessibilityLabel("Hablar")
            TextField("Pregúntale a JARVIS…", text: $text, axis: .vertical)
                .lineLimit(1...4).focused($typing).submitLabel(.send)
                .padding(.horizontal, 16).padding(.vertical, 11)
                .background(Capsule().fill(Color.black.opacity(0.45))).overlay(Capsule().stroke(Color.jvCyan.opacity(0.6)))
                .onSubmit(send)
            Button(action: send) {
                Image(systemName: "arrow.right").font(.system(size: 18, weight: .bold)).foregroundStyle(Color.jvBg)
                    .frame(width: 44, height: 44).background(Circle().fill(Color.jvCyan))
            }
            .accessibilityLabel("Enviar")
        }
        .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 6)
        .background(Color.jvBg.opacity(0.92).ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Color.jvCyan.opacity(0.28)).frame(height: 1) }
    }

    private func send() {
        let t = text
        text = ""
        brain.ask(t)
    }
}

struct CardView: View {
    let card: Card
    @State private var done: Set<UUID> = []
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(card.title).font(.system(size: 13, weight: .semibold, design: .monospaced)).kerning(1).foregroundStyle(Color.jvCyan)
            ForEach(Array(card.lines.enumerated()), id: \.offset) { i, line in
                Text(line).font(.system(size: i == 0 ? 16 : 14)).foregroundStyle(i == 0 ? Color.jvIce : Color.jvMuted)
            }
            if !card.buttons.isEmpty {
                HStack {
                    ForEach(card.buttons) { b in
                        Button {
                            if let u = b.url { openURL(u) }
                            if let a = b.action, !done.contains(b.id) { a(); done.insert(b.id) }
                        } label: {
                            Text(done.contains(b.id) ? "Hecho ✓" : b.label).font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(b.url != nil ? Color.jvBg : Color.jvIce)
                                .padding(.horizontal, 16).frame(minHeight: 44)
                                .background(RoundedRectangle(cornerRadius: 10).fill(b.url != nil ? Color.jvCyan : Color.jvCyan.opacity(0.12)))
                        }
                        .disabled(done.contains(b.id))
                    }
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.45)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.jvCyan.opacity(0.28)))
    }
}

struct SettingsView: View {
    @EnvironmentObject var brain: Brain
    @Environment(\.dismiss) private var dismiss
    @State private var about = AboutStore.text
    @State private var memories = MemoryStore.all()
    @State private var geminiKey = Gemini.key

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $about).frame(minHeight: 140)
                } header: { Text("Sobre mí") } footer: {
                    Text("JARVIS lo lee en cada conversación: a qué se dedica, sus clientes, cómo quiere que le hable. Se guarda solo en este iPhone.")
                }
                Section {
                    SecureField("Clave de Gemini (AIza…)", text: $geminiKey).textInputAutocapitalization(.never).autocorrectionDisabled()
                } header: { Text("Internet y preguntas difíciles") } footer: {
                    Text("Apple Intelligence responde dentro del iPhone. Para internet, noticias o preguntas difíciles, JARVIS pregunta a Gemini de Google. La clave es gratis y sin tarjeta: aistudio.google.com/apikey → Create API key. En el plan gratuito, Google puede usar esas preguntas para mejorar sus productos.")
                }
                Section("Voz") {
                    Toggle("Responder en voz alta", isOn: $brain.speakReplies)
                    Text("Para una voz mucho más natural, descargue una voz «Mejorada» o «Premium» en Ajustes > Accesibilidad > Contenido leído > Voces > Español.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Memoria") {
                    if memories.isEmpty { Text("Nada guardado todavía.").foregroundStyle(.secondary) }
                    ForEach(memories) { m in Text(m.text) }
                        .onDelete { idx in idx.map { memories[$0].id }.forEach { _ = MemoryStore.remove(id: $0) }; memories = MemoryStore.all(); brain.memoryChanged() }
                }
                Section {
                    Button("Nueva conversación") { brain.newConversation(); dismiss() }
                }
            }
            .navigationTitle("Ajustes")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { AboutStore.text = about; Gemini.key = geminiKey; brain.memoryChanged(); dismiss() }
                }
            }
        }
    }
}
