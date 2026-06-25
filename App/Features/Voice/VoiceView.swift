import SwiftUI
import OpenWebUIKit

/// An existing chat to resume in voice mode (passed from a chat's voice button).
struct VoiceSeed: Identifiable {
    let id = UUID()
    let chatID: String?
    let messages: [OWMessage]
    var model: String? = nil
}

/// Voice-first conversation screen — a hands-free "talk to it" companion.
/// Tap the orb to start; it then loops listen → think → speak on its own.
///
/// Two entry points: the **Voz tab** (always a fresh conversation) and a chat's
/// voice button (`seed` set → resumes that conversation, saving back to it).
struct VoiceView: View {
    let app: AppState
    let seed: VoiceSeed?
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @StateObject private var convo: VoiceConversation
    @ObservedObject private var speech = SpeechManager.shared
    @EnvironmentObject private var themes: ThemeStore
    @StateObject private var personas = PersonaStore()
    @State private var pulse = false
    @State private var showSettings = false
    @State private var showCapture = false
    @State private var showPrivateList = false
    @State private var showPersonas = false
    @State private var showHistory = false
    @State private var showContextEditor = false
    @State private var contextDraft = ""

    init(app: AppState, seed: VoiceSeed? = nil) {
        self.app = app
        self.seed = seed
        _convo = StateObject(wrappedValue: VoiceConversation(client: app.client,
                                                             completions: app.completions,
                                                             models: app.models))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.bg.ignoresSafeArea()
                if theme.backdrop { ThemeBackdrop(theme: theme) }
                VStack(spacing: 0) {
                    contextBar
                    transcript
                    Spacer(minLength: 8)
                    orb
                    statusLine
                    Spacer(minLength: 8)
                    controlButton
                }
                .padding(16)
            }
            .navigationTitle(convo.isPrivate ? "Conversa privada 🔒" : "Companion")
            .inlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .barLeading) {
                    if seed != nil {
                        Button("Fechar") { convo.stop(); dismiss() }.foregroundStyle(theme.accent)
                    } else {
                        Menu {
                            Button { showHistory = true } label: { Label("Conversas", systemImage: "clock.arrow.circlepath") }
                            Button { showSettings = true } label: { Label("Configurações", systemImage: "gearshape") }
                            Button { showCapture = true } label: { Label("Capturar ideias", systemImage: "ear") }
                            Divider()
                            if convo.isPrivate {
                                Button { convo.reset() } label: { Label("Sair do modo privado", systemImage: "lock.open") }
                            } else {
                                Button { convo.reset(); convo.isPrivate = true } label: { Label("Conversa privada", systemImage: "lock") }
                            }
                            Button {
                                Task { if await PrivateVault.shared.unlock() { showPrivateList = true } }
                            } label: { Label("Conversas privadas", systemImage: "lock.rectangle.stack") }
                            if !convo.turns.isEmpty {
                                Divider()
                                Button { convo.reset() } label: { Label("Nova conversa", systemImage: "square.and.pencil") }
                            }
                        } label: {
                            Image(systemName: convo.isPrivate ? "lock.fill" : "ellipsis.circle")
                                .foregroundStyle(theme.accent)
                        }
                    }
                }
                ToolbarItem(placement: .barTrailing) { personaPicker }
            }
        }
        .tint(theme.accent)
        .sheet(isPresented: $showSettings) {
            SettingsView().environmentObject(app).environmentObject(themes)
                .environmentObject(personas).macWindow()
        }
        .cover(isPresented: $showCapture) {
            CaptureView(app: app).environment(\.theme, theme).macWindow()
        }
        .cover(isPresented: $showPrivateList, onDismiss: { PrivateVault.shared.lock() }) {
            PrivateConversationsView().environment(\.theme, theme).macWindow()
        }
        .sheet(isPresented: $showPersonas) {
            PersonaManagerView(personas: personas, app: app).environment(\.theme, theme).macWindow()
        }
        .sheet(isPresented: $showHistory) {
            HistoryView(app: app) { chatID, messages, model in
                showHistory = false
                convo.resume(chatID: chatID, messages: messages, model: model)
            }
            .environment(\.theme, theme).macWindow()
        }
        .alert("Sobre o que estamos?", isPresented: $showContextEditor) {
            TextField("ex: jogo do Brasil, reunião…", text: $contextDraft)
            Button("Cancelar", role: .cancel) {}
            Button("OK") { convo.sessionContext = contextDraft.trimmingCharacters(in: .whitespacesAndNewlines) }
        } message: {
            Text("O companheiro usa isso como contexto e busca na web quando precisa.")
        }
        .onChange(of: convo.phase) { _, p in
            pulse = (p == .listening || p == .speaking)
        }
        .onChange(of: personas.selectedID) { _, _ in convo.persona = personas.selected }
        .onAppear {
            if speech.useServer { Task { await speech.loadServerVoices() } }
            if let seed { convo.seedOnce(chatID: seed.chatID, messages: seed.messages, model: seed.model) }
            else if !convo.active { convo.reset() }   // tab → always a new conversation
            // Companion: drive the conversation from the selected persona + voice-switch.
            convo.persona = personas.selected
            convo.resolvePersonaSwitch = { [weak personas] in personas?.match(in: $0) }
            convo.onPersonaChanged = { [weak personas] p in personas?.select(p.id) }
        }
    }

    /// Per-conversation TTS voice (only for the server engine, which advertises voices).
    @ViewBuilder private var voicePicker: some View {
        if speech.useServer && !speech.serverVoices.isEmpty {
            Menu {
                Button("Voz padrão") { convo.setVoice("") }
                ForEach(speech.serverVoices) { v in Button(v.name) { convo.setVoice(v.id) } }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "person.wave.2").font(.system(size: 9))
                    Text(speech.serverVoices.first { $0.id == convo.ttsVoice }?.name ?? "Voz")
                        .font(.ody(size: 11, design: .monospaced)).lineLimit(1)
                }.foregroundStyle(theme.accent)
            }
        }
    }

    // MARK: - Transcript

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(convo.turns) { turn in
                        bubble(turn).id(turn.id)
                    }
                    if !convo.liveText.isEmpty {
                        bubble(.init(role: "user", text: convo.liveText)).opacity(0.6)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
            }
            .onChange(of: convo.turns.count) { _, _ in withAnimation { proxy.scrollTo("bottom") } }
            .onChange(of: convo.reply) { _, _ in proxy.scrollTo("bottom") }
        }
    }

    private func bubble(_ turn: VoiceConversation.Turn) -> some View {
        let isUser = turn.role == "user"
        let playing = !isUser && (speech.isSpeaking(turn.id) || speech.isPreparing(turn.id))
        return HStack {
            if isUser { Spacer(minLength: 40) }
            Text(turn.text.isEmpty ? "…" : turn.text)
                .font(.ody(.subheadline, design: .monospaced))
                .foregroundStyle(theme.fg)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(isUser ? theme.userBubble : theme.aiBubble,
                            in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14)
                    .stroke(playing ? theme.accent : theme.border, lineWidth: playing ? 1.5 : 1))
                .overlay(alignment: .bottomTrailing) {
                    if playing {
                        Image(systemName: "speaker.wave.2.fill").font(.system(size: 9))
                            .foregroundStyle(theme.accent).padding(5)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: 14))
                .onTapGesture { if !isUser { replay(turn) } }
            if !isUser { Spacer(minLength: 40) }
        }
    }

    /// Tap an AI bubble to hear it again. Gated to when the live loop isn't running
    /// so the replay can't collide with the conversation's own playback/advance.
    private func replay(_ turn: VoiceConversation.Turn) {
        guard !convo.active, !turn.text.isEmpty else { return }
        speech.voiceOverride = convo.persona.voice ?? (convo.ttsVoice.isEmpty ? nil : convo.ttsVoice)
        speech.toggle(turn.text, id: turn.id)
    }

    // MARK: - Orb

    private var orb: some View {
        ZStack {
            Circle()
                .fill(theme.accent.opacity(0.18))
                .frame(width: 190, height: 190)
                .scaleEffect(pulse ? 1.12 : 0.9)
                .animation(pulse ? .easeInOut(duration: 0.9).repeatForever(autoreverses: true)
                                 : .easeOut(duration: 0.3), value: pulse)
            Circle()
                .fill(theme.accent.opacity(0.30))
                .frame(width: 140, height: 140)
            Circle()
                .fill(theme.accent)
                .frame(width: 104, height: 104)
            Group {
                switch convo.phase {
                case .thinking:
                    ProgressView().tint(theme.bg).controlSize(.large)
                default:
                    Image(systemName: orbIcon).font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(theme.bg)
                        .symbolEffect(.variableColor.iterative, isActive: convo.phase == .speaking)
                }
            }
        }
        .contentShape(Circle())
        .onTapGesture { convo.tapOrb() }
    }

    private var orbIcon: String {
        switch convo.phase {
        case .listening: return "waveform"
        case .speaking:  return "speaker.wave.3.fill"
        default:         return "mic.fill"
        }
    }

    private var statusLine: some View {
        Text(statusText)
            .font(.ody(.subheadline, design: .monospaced))
            .foregroundStyle(theme.secondaryText)
            .padding(.top, 14)
            .multilineTextAlignment(.center)
    }

    private var statusText: String {
        if let e = convo.error { return e }
        switch convo.phase {
        case .idle:      return convo.active ? "…" : "Toque para conversar"
        case .listening: return "Ouvindo…"
        case .thinking:
            if convo.transcribing {
                let pct = convo.sttProgress > 0 ? " \(Int(convo.sttProgress * 100))%" : ""
                return "Transcrevendo\(pct)… (toque pra cancelar)"
            }
            return "Pensando…"
        case .speaking:  return "Falando…"
        }
    }

    // MARK: - Controls

    private var controlButton: some View {
        Button { convo.toggleSession() } label: {
            HStack(spacing: 8) {
                Image(systemName: convo.active ? "stop.fill" : "mic.fill")
                Text(convo.active ? "Encerrar" : "Iniciar conversa")
                    .font(.ody(.headline, design: .monospaced))
            }
            .frame(maxWidth: .infinity).padding(.vertical, 15)
            .background(convo.active ? theme.panel : theme.accent,
                        in: RoundedRectangle(cornerRadius: 14))
            .foregroundStyle(convo.active ? theme.accent : .white)
            .overlay(RoundedRectangle(cornerRadius: 14)
                .stroke(convo.active ? theme.accent : .clear, lineWidth: 1))
        }
    }

    private var modelPicker: some View {
        Menu {
            ForEach(convo.models) { m in Button(m.shortName) { convo.model = m.id } }
        } label: {
            HStack(spacing: 3) {
                Text(convo.models.first { $0.id == convo.model }?.shortName ?? "Modelo")
                    .font(.ody(size: 11, design: .monospaced)).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 8))
            }
            .foregroundStyle(theme.accent).frame(maxWidth: 140, alignment: .trailing)
        }
    }

    /// Active persona — switch by tapping (or by voice: "chama o Jarvis").
    private var personaPicker: some View {
        Menu {
            ForEach(personas.personas.filter { !$0.adult || Persona.adultUnlocked }) { p in
                Button { personas.select(p.id) } label: {
                    let title = p.adult ? "\(p.name) · 18+" : p.name
                    if p.id == personas.selectedID { Label(title, systemImage: "checkmark") }
                    else { Text(title) }
                }
            }
            Divider()
            Button { showPersonas = true } label: {
                Label("Gerenciar personas…", systemImage: "person.crop.circle.badge.plus")
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "person.crop.circle").font(.system(size: 11))
                Text(personas.selected.name).font(.ody(size: 12, design: .monospaced)).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 8))
            }.foregroundStyle(theme.accent)
        }
    }

    /// "Sobre o que estamos?" context + web-search toggle (companion mode).
    private var contextBar: some View {
        HStack(spacing: 8) {
            Button {
                contextDraft = convo.sessionContext
                showContextEditor = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "target").font(.system(size: 11))
                    Text(convo.sessionContext.isEmpty ? "Definir contexto" : convo.sessionContext)
                        .font(.ody(size: 12, design: .monospaced)).lineLimit(1)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .foregroundStyle(convo.sessionContext.isEmpty ? theme.secondaryText : theme.fg)
                .background(theme.panel, in: Capsule())
                .overlay(Capsule().stroke(theme.border, lineWidth: 1))
            }
            Spacer(minLength: 0)
            Button { convo.webSearch.toggle() } label: {
                HStack(spacing: 4) {
                    Image(systemName: "globe").font(.system(size: 11))
                    Text("Web").font(.ody(size: 12, design: .monospaced))
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .foregroundStyle(convo.webSearch ? .white : theme.secondaryText)
                .background(convo.webSearch ? theme.accent : theme.panel, in: Capsule())
                .overlay(Capsule().stroke(theme.border, lineWidth: convo.webSearch ? 0 : 1))
            }
        }
        .padding(.bottom, 8)
    }
}
