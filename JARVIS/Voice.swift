import Foundation
import AVFoundation
import Speech

/// Voice in and out, all on the iPhone.
/// In: Apple's speech recognition (on-device when available). When he stops talking for a moment,
/// the words go straight to JARVIS: nothing is typed into the text box.
/// Out: the iPhone's own voices. After a spoken reply, it listens again (hands-free) until he taps the reactor.
@MainActor
final class Voice: NSObject, AVSpeechSynthesizerDelegate {
    private weak var brain: Brain?
    private let synth = AVSpeechSynthesizer()
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognition: SFSpeechRecognitionTask?
    private var silenceTimer: Timer?
    private var giveUpTimer: Timer?
    private var spokenText = ""
    private var speakDone: CheckedContinuation<Void, Never>?
    private(set) var listening = false
    var handsFree = true

    static let silence: TimeInterval = 1.1

    init(brain: Brain) {
        self.brain = brain
        super.init()
        synth.delegate = self
    }

    // MARK: listening

    func toggle() {
        if listening { handsFree = false; finish(send: true); return }
        if brain?.mode == .speaking { handsFree = false; stopSpeaking(); return }
        handsFree = true
        listen(auto: false)
    }

    func listen(auto: Bool) {
        guard !listening, let brain, brain.mode != .thinking else { return }
        Task {
            guard await authorize() else {
                brain.note("Necesito permiso para el micrófono y el reconocimiento de voz. Actívelo en Ajustes > JARVIS.")
                return
            }
            do { try start(auto: auto) } catch {
                brain.note("No pude abrir el micrófono: \(error.localizedDescription)")
                stopEngine()
            }
        }
    }

    private func authorize() async -> Bool {
        let speech = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
        guard speech == .authorized else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    private func recognizer() -> SFSpeechRecognizer? {
        let lang = Locale.preferredLanguages.first ?? "es-ES"
        return SFSpeechRecognizer(locale: Locale(identifier: lang.hasPrefix("en") ? "en-US" : "es-ES"))
    }

    private func start(auto: Bool) throws {
        guard let rec = recognizer(), rec.isAvailable else { brain?.note("El reconocimiento de voz no está disponible ahora."); return }
        let audio = AVAudioSession.sharedInstance()
        try audio.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP, .duckOthers])
        try audio.setActive(true, options: .notifyOthersOnDeactivation)

        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        if rec.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }
        req.addsPunctuation = true
        req.taskHint = .dictation
        request = req
        spokenText = ""

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            req.append(buffer)
            let level = Voice.rms(buffer)
            Task { @MainActor in self?.brain?.level = level }
        }
        engine.prepare()
        try engine.start()
        listening = true
        brain?.mode = .listening
        brain?.heard = ""

        recognition = rec.recognitionTask(with: req) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                if let result {
                    self.spokenText = result.bestTranscription.formattedString
                    self.brain?.heard = self.spokenText
                    self.giveUpTimer?.invalidate()
                    self.silenceTimer?.invalidate()
                    self.silenceTimer = Timer.scheduledTimer(withTimeInterval: Voice.silence, repeats: false) { _ in
                        Task { @MainActor in self.finish(send: true) }
                    }
                    if result.isFinal { self.finish(send: true) }
                } else if error != nil {
                    self.finish(send: true)
                }
            }
        }
        // nothing said: stop quietly (on a hands-free turn too, so it never listens forever)
        giveUpTimer = Timer.scheduledTimer(withTimeInterval: auto ? 7 : 10, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.finish(send: false) }
        }
    }

    private func finish(send: Bool) {
        guard listening else { return }
        listening = false
        silenceTimer?.invalidate(); giveUpTimer?.invalidate()
        request?.endAudio()
        recognition?.cancel()
        stopEngine()
        let text = spokenText.trimmingCharacters(in: .whitespacesAndNewlines)
        brain?.level = 0
        if brain?.mode == .listening { brain?.mode = .idle }
        if send && !text.isEmpty { brain?.ask(text, spoken: true) } else { brain?.heard = "" }
    }

    private func stopEngine() {
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        request = nil; recognition = nil
    }

    nonisolated static func rms(_ buffer: AVAudioPCMBuffer) -> Double {
        guard let ch = buffer.floatChannelData?[0] else { return 0 }
        let n = Int(buffer.frameLength)
        guard n > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<n { sum += ch[i] * ch[i] }
        return min(1, Double(sqrt(sum / Float(n))) * 8)
    }

    // MARK: speaking

    func speak(_ text: String) async {
        let audio = AVAudioSession.sharedInstance()
        try? audio.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP, .duckOthers])
        try? audio.setActive(true)
        let u = AVSpeechUtterance(string: text)
        let english = text.range(of: #"\b(the|you|sir|your|is|and)\b"#, options: [.regularExpression, .caseInsensitive]) != nil && text.range(of: "[ñáéíóú¿¡]", options: .regularExpression) == nil
        u.voice = Voice.bestVoice(english ? "en-GB" : "es-ES")
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.02
        brain?.mode = .speaking
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            speakDone = c
            synth.speak(u)
        }
        if brain?.mode == .speaking { brain?.mode = .idle }
    }

    /// The best installed voice for the language: premium or enhanced ones first (download them in
    /// Ajustes > Accesibilidad > Contenido leído > Voces for a much more natural JARVIS).
    static func bestVoice(_ lang: String) -> AVSpeechSynthesisVoice? {
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == lang }
        return voices.first { $0.quality == .premium } ?? voices.first { $0.quality == .enhanced } ?? AVSpeechSynthesisVoice(language: lang)
    }

    func stopSpeaking() {
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        resumeSpeak()
    }

    func stopAll() { handsFree = false; finish(send: false); stopSpeaking() }

    private func resumeSpeak() { speakDone?.resume(); speakDone = nil }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in self.resumeSpeak() }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) {
        Task { @MainActor in self.resumeSpeak() }
    }
}
