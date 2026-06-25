import Foundation
import Combine
import OpenWebUIKit

/// **Ambient capture** (P2): a session you toggle on (gaming, a movie) where the
/// companion just *listens* continuously and transcribes what you say — no
/// back-and-forth. On stop it asks the LLM to pull out the ideas/tasks and saves
/// everything as a **Note** (a future-RAG source). Reuses the STT engine +
/// energy/native endpointing from the conversation loop.
@MainActor
final class CaptureSession: ObservableObject {
    enum Phase: Equatable { case idle, listening, saving }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var active = false
    @Published var lines: [String] = []     // captured utterances, in order
    @Published var live = ""                // current partial transcript
    @Published var error: String?
    @Published var savedTitle: String?      // set after a successful save

    let models: [OWModel]
    @Published var model: String?

    private let client: OpenWebUIClient
    private let completions: ChatCompletionsClient
    private let voice = VoiceInputManager()

    private var cancellables = Set<AnyCancellable>()
    private var silenceTimer: Timer?
    private var lastPartial = ""
    private var lastChange = Date()
    private var heardSpeech = false
    private var lastLoud = Date()
    private let speechLevel: Float = 0.04
    private let endpointSilence: TimeInterval = 1.6
    private var sttIsNative: Bool {
        let e = UserDefaults.standard.string(forKey: "voice.stt.engine")
        return e != "model" && e != "server"
    }

    init(client: OpenWebUIClient, completions: ChatCompletionsClient, models: [OWModel]) {
        self.client = client
        self.completions = completions
        self.models = models
        self.model = models.first?.id
        voice.client = client
        voice.$partialText.receive(on: RunLoop.main)
            .sink { [weak self] t in self?.partialChanged(t) }.store(in: &cancellables)
        voice.$level.receive(on: RunLoop.main)
            .sink { [weak self] l in self?.levelChanged(l) }.store(in: &cancellables)
        voice.$error.receive(on: RunLoop.main)
            .sink { [weak self] e in if let e { self?.error = e } }.store(in: &cancellables)
    }

    func toggle() {
        if active { finish() } else { Task { await start() } }
    }

    func start() async {
        guard !active else { return }
        active = true; error = nil; savedTitle = nil
        await listen()
    }

    // MARK: - Continuous listening

    private func listen() async {
        guard active else { return }
        live = ""; lastPartial = ""; heardSpeech = false
        guard await voice.start() else { active = false; phase = .idle; return }
        phase = .listening
        lastChange = Date(); lastLoud = Date()
        silenceTimer?.invalidate()
        silenceTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkSilence() }
        }
    }

    private func partialChanged(_ t: String) {
        guard phase == .listening else { return }
        live = t
        if t != lastPartial { lastPartial = t; lastChange = Date() }
    }

    private func levelChanged(_ l: Float) {
        guard phase == .listening else { return }
        if l > speechLevel { heardSpeech = true; lastLoud = Date() }
    }

    private func checkSilence() {
        guard phase == .listening else { return }
        if sttIsNative {
            guard !lastPartial.isEmpty else { return }
            if Date().timeIntervalSince(lastChange) > endpointSilence { capture() }
        } else {
            guard heardSpeech else { return }
            if Date().timeIntervalSince(lastLoud) > endpointSilence { capture() }
        }
    }

    /// Endpoint reached → grab the utterance, append, keep listening.
    private func capture() {
        silenceTimer?.invalidate(); silenceTimer = nil
        Task {
            let text = await voice.stop()
            guard active else { return }
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { lines.append(t) }
            live = ""
            await listen()
        }
    }

    // MARK: - Stop + save

    /// Stop the session, extract the ideas, and save everything as a Note.
    func finish() {
        active = false
        silenceTimer?.invalidate(); silenceTimer = nil
        voice.cancel()
        let transcript = lines.joined(separator: "\n")
        guard !transcript.isEmpty else { phase = .idle; return }
        phase = .saving
        let snapshot = transcript
        Task {
            let ideas = await extractIdeas(from: snapshot)
            let title = "Ideias — \(Self.dateString())"
            let body = """
            ## Ideias
            \(ideas.isEmpty ? "—" : ideas)

            ---

            ## Transcrição
            \(snapshot)
            """
            // On-device memory: index so the companion can recall this later
            // (private, offline). Ideas (concise) first, then the raw transcript.
            let memory = ideas.isEmpty ? snapshot : (ideas + "\n" + snapshot)
            Task.detached { LocalRAG.shared.index(memory, source: title) }
            do {
                _ = try await client.createNote(title: title, markdown: body)
                savedTitle = title
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            // Optional server-side RAG backend (find-or-create the Companion KB).
            await ServerRAG.shared.push(memory, title: title, client: client)
            phase = .idle
        }
    }

    private func extractIdeas(from transcript: String) async -> String {
        guard let model else { return "" }
        let sys = """
        Você recebe uma transcrição solta de alguém pensando alto (pode ter besteira no meio). \
        Extraia em bullets curtos APENAS as ideias, tarefas e insights úteis; ignore o resto. \
        Português do Brasil. Responda só com os bullets, sem preâmbulo.
        """
        let msgs = [OWChatMessageInput(role: "system", text: sys),
                    OWChatMessageInput(role: "user", text: transcript)]
        var out = ""
        do {
            for try await u in completions.stream(model: model, messages: msgs) {
                if case .textDelta(let d) = u { out += d }
            }
        } catch { return "" }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func dateString() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.dateFormat = "dd/MM/yyyy HH:mm"
        return f.string(from: Date())
    }
}
