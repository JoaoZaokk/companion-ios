import SwiftUI

struct VoiceSettingsView: View {
    @Environment(\.theme) private var theme
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var personas: PersonaStore
    @StateObject private var downloads = ModelDownloadManager.shared
    @ObservedObject private var speech = SpeechManager.shared
    @State private var showPersonas = false

    @AppStorage("voice.stt.engine") private var sttEngine = "native"
    @AppStorage("voice.stt.model") private var sttModelID = ""
    @AppStorage("voice.tts.engine") private var ttsEngine = "native"
    @AppStorage("voice.tts.pocketVoice") private var pocketVoice = "alba"
    @AppStorage("voice.tts.serverVoice") private var serverVoice = ""
    @AppStorage("voice.tts.serverModel") private var serverModel = ""
    @AppStorage("voice.bargein.enabled") private var bargeEnabled = true
    @AppStorage("voice.bargein.sensitivity") private var bargeSensitivity = 0.5
    @AppStorage("voice.endpoint.pause") private var endpointPause = 2.5
    @AppStorage("voice.rag.server") private var serverRAG = false
    @AppStorage("personas.adult.unlocked") private var adultPersonas = false
    @State private var langFilter = "all"

    private var lang: VoiceLang? { VoiceLang(rawValue: langFilter) }

    var body: some View {
        List {
            Section {
                Picker("Reconhecimento (STT)", selection: $sttEngine) {
                    Text("Nativo iOS").tag("native")
                    Text("Modelo on-device").tag("model")
                    Text("Servidor").tag("server")
                }
                if sttEngine == "model" {
                    LabeledContent("Modelo ativo", value: modelName(sttModelID) ?? "nenhum")
                }
            } header: { Text("Voz → Texto") } footer: {
                Text("Nativo = transcrição ao vivo enquanto você fala (tipo Claude/Gemini). \"Modelo\" = Whisper offline no aparelho. \"Servidor\" = o Whisper do seu Open WebUI (envia o áudio e transcreve no fim).")
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                Picker("Voz da IA (TTS)", selection: $ttsEngine) {
                    Text("Nativo iOS").tag("native")
                    Text("Neural pt-BR").tag("neural")
                    Text("Servidor").tag("server")
                }
                if ttsEngine == "server" {
                    if !speech.serverVoices.isEmpty {
                        Picker("Voz", selection: $serverVoice) {
                            Text("Padrão do servidor").tag("")
                            ForEach(speech.serverVoices) { v in Text(v.name).tag(v.id) }
                        }
                    } else {
                        TextField("Voz (ex: alloy, nova, onyx)", text: $serverVoice)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    TextField("Modelo (ex: tts-1 — opcional)", text: $serverModel)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button {
                        speech.toggle("Olá! Esta é a voz do servidor.", id: "__test__")
                    } label: {
                        if speech.isPreparing("__test__") {
                            HStack { ProgressView(); Text("Sintetizando…") }
                        } else {
                            Label("Testar voz", systemImage: "speaker.wave.2")
                        }
                    }
                    if let e = speech.neuralError {
                        Text(e).font(.footnote).foregroundStyle(theme.accent)
                    }
                }
                if ttsEngine == "neural" {
                    Picker("Voz", selection: $pocketVoice) {
                        ForEach(PocketVoices.portuguese, id: \.self) { Text($0).tag($0) }
                    }
                    if speech.neuralReady {
                        Button {
                            speech.toggle("Oi! Eu sou a sua companhia de voz. Tudo bem com você?",
                                          id: "__neuraltest__")
                        } label: {
                            if speech.isPreparing("__neuraltest__") || speech.isSpeaking("__neuraltest__") {
                                HStack(spacing: 8) { ProgressView(); Text("Tocando…") }
                            } else {
                                Label("Ouvir \"\(pocketVoice)\"", systemImage: "speaker.wave.2")
                            }
                        }
                    }
                    if speech.isPreparing("__prepare__") {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text(speech.neuralProgress > 0.001
                                     ? "Baixando voz neural… \(Int(speech.neuralProgress * 100))%"
                                     : "Preparando voz neural…")
                            }
                            if speech.neuralProgress > 0.001 {
                                ProgressView(value: speech.neuralProgress).tint(theme.accent)
                            }
                        }
                    } else {
                        Button { speech.prepareNeural() } label: {
                            if speech.neuralReady {
                                Label("Voz neural pronta", systemImage: "checkmark.circle.fill")
                                    .foregroundStyle(theme.green)
                            } else {
                                Label("Baixar voz neural (~550 MB)", systemImage: "arrow.down.circle")
                            }
                        }
                        .disabled(speech.neuralReady)
                    }
                    if let e = speech.neuralError {
                        Text(e).font(.footnote).foregroundStyle(theme.accent)
                    }
                }
            } header: { Text("Texto → Voz") } footer: {
                Text("Neural = PocketTTS em português (CoreML/Neural Engine), bem mais natural que a voz nativa. Baixa ~550 MB on-device na primeira vez; roda só no iPhone físico (não no simulador).")
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                Toggle("Interromper ao falar (barge-in)", isOn: $bargeEnabled)
                if bargeEnabled {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Sensibilidade").font(.ody(.subheadline, design: .monospaced))
                            Spacer()
                            Text(bargeSensitivity > 0.66 ? "Alta" : bargeSensitivity < 0.34 ? "Baixa" : "Média")
                                .font(.ody(size: 11, design: .monospaced)).foregroundStyle(theme.secondaryText)
                        }
                        Slider(value: $bargeSensitivity, in: 0...1)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Pausa para encerrar").font(.ody(.subheadline, design: .monospaced))
                        Spacer()
                        Text(String(format: "%.1f s", endpointPause))
                            .font(.ody(size: 11, design: .monospaced)).foregroundStyle(theme.secondaryText)
                    }
                    Slider(value: $endpointPause, in: 1.5...4.0, step: 0.1)
                }
            } header: { Text("Conversa por voz") } footer: {
                Text("Barge-in: enquanto a IA fala, começar a falar corta a resposta. Sensibilidade alta interrompe com pouca voz (mas pode disparar com o eco). \n\"Pausa para encerrar\": quanto tempo de silêncio finaliza sua fala nos modos Whisper/Servidor (eles não têm transcrição ao vivo). Aumente se ele estiver te cortando no meio.")
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                Toggle("Memória no servidor (RAG)", isOn: $serverRAG)
            } header: { Text("Memória") } footer: {
                Text("Por padrão, suas ideias capturadas viram memória só no aparelho (privada, offline). Ligando isto, elas também vão para uma Base de Conhecimento \"Companion\" no seu Open WebUI — memória compartilhada entre dispositivos, com a busca feita pelo servidor. (Conversas privadas nunca entram.)")
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                Button { showPersonas = true } label: {
                    HStack {
                        Label("Gerenciar personas", systemImage: "person.2.crop.square.stack.fill")
                            .foregroundStyle(theme.fg)
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(theme.secondaryText)
                    }
                }
                NavigationLink {
                    HouseRulesView()
                } label: {
                    Label("Regras base", systemImage: "checkmark.shield").foregroundStyle(theme.fg)
                }
                Toggle("Liberar personas 18+", isOn: $adultPersonas)
            } header: { Text("Personas") } footer: {
                Text("Abra \"Gerenciar personas\" acima para criar suas personas, usar os modelos prontos (Faísca, Escriba, Locutor, Crítico, O Vigia) ou — com o 18+ ligado — a companhia romântica (Bella, Lana, Mia). Recomendado usar o 18+ no modo de conversa privada (Face ID).")
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Filtrar catálogo por idioma") {
                Picker("Idioma", selection: $langFilter) {
                    Text("Todos").tag("all")
                    ForEach(VoiceLang.allCases, id: \.rawValue) { l in
                        Text("\(l.flag) \(l.label)").tag(l.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            }

            modelSection(title: "Modelos STT · Whisper", task: .stt,
                         selectedID: sttModelID) { id in sttModelID = id; sttEngine = "model" }

            if downloads.totalInstalledBytes() > 0 {
                Section {
                    LabeledContent("Espaço usado",
                                   value: ByteCountFormatter.string(fromByteCount: downloads.totalInstalledBytes(), countStyle: .file))
                }
            }
        }
        .navigationTitle("Voz e modelos")
        .inlineNavTitle()
        .scrollContentBackground(.hidden)
        .background(theme.bg)
        .tint(theme.accent)
        .onAppear { downloads.refresh() }
        .task(id: ttsEngine) { if ttsEngine == "server" { await speech.loadServerVoices() } }
        .sheet(isPresented: $showPersonas) {
            PersonaManagerView(personas: personas, app: app).environment(\.theme, theme).macWindow()
        }
        .alert("Erro no download", isPresented: Binding(get: { downloads.error != nil }, set: { if !$0 { downloads.error = nil } })) {
            Button("OK") { downloads.error = nil }
        } message: { Text(downloads.error ?? "") }
    }

    private func modelName(_ id: String) -> String? {
        VoiceCatalog.all.first { $0.id == id }?.name
    }

    /// ⚡ = Core ML / Neural Engine acceleration for a Whisper model.
    @ViewBuilder
    private func coreMLControl(_ model: VoiceModel) -> some View {
        if let p = downloads.coreMLProgress(model) {
            HStack(spacing: 4) {
                Text("\(Int(p * 100))%").font(.ody(size: 9, design: .monospaced)).foregroundStyle(theme.secondaryText)
                Button { downloads.cancelCoreML(model) } label: { Image(systemName: "xmark.circle") }
                    .buttonStyle(.borderless)
            }
        } else if downloads.hasCoreML(model) {
            Button { downloads.deleteCoreML(model) } label: {
                Image(systemName: "bolt.fill").font(.ody(size: 18)).foregroundStyle(theme.green)
            }
            .buttonStyle(.borderless)
        } else {
            Button { downloads.downloadCoreML(model) } label: {
                Image(systemName: "bolt").font(.ody(size: 18)).foregroundStyle(theme.secondaryText)
            }
            .buttonStyle(.borderless)
        }
    }

    @ViewBuilder
    private func modelSection(title: String, task: VoiceTask, selectedID: String, select: @escaping (String) -> Void) -> some View {
        let models = VoiceCatalog.filtered(task: task, lang: lang)
        ForEach(VoiceModel.Bucket.allCases, id: \.rawValue) { bucket in
            let items = models.filter { $0.bucket == bucket }
            if !items.isEmpty {
                Section("\(title) · \(bucket.rawValue)") {
                    ForEach(items) { model in
                        modelRow(model, selected: selectedID == model.id, select: select)
                    }
                }
            }
        }
    }

    private func modelRow(_ model: VoiceModel, selected: Bool, select: @escaping (String) -> Void) -> some View {
        HStack(spacing: 10) {
            Text(model.lang.flag)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.name).font(.ody(.subheadline, design: .monospaced)).foregroundStyle(theme.fg)
                Text(model.humanSize).font(.ody(size: 10, design: .monospaced)).foregroundStyle(theme.secondaryText)
            }
            Spacer()
            trailing(model, selected: selected, select: select)
        }
        .listRowBackground(theme.bg)
    }

    @ViewBuilder
    private func trailing(_ model: VoiceModel, selected: Bool, select: @escaping (String) -> Void) -> some View {
        if downloads.isBundled(model) {
            // Shipped inside the app (Base + CoreML) — can't be removed.
            HStack(spacing: 12) {
                Image(systemName: "bolt.fill").font(.ody(size: 15)).foregroundStyle(theme.green)
                Text("no app").font(.ody(size: 9, design: .monospaced)).foregroundStyle(theme.secondaryText)
                Button { select(model.id) } label: {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.ody(size: 20)).foregroundStyle(selected ? theme.green : theme.secondaryText)
                }
                .buttonStyle(.borderless)
            }
        } else if let p = downloads.progress[model.id] {
            HStack(spacing: 8) {
                Text("\(Int(p * 100))%").font(.ody(size: 10, design: .monospaced)).foregroundStyle(theme.secondaryText)
                Button { downloads.cancel(model) } label: { Image(systemName: "xmark.circle") }
                    .buttonStyle(.borderless)
            }
        } else if downloads.isInstalled(model) {
            HStack(spacing: 16) {
                // Core ML (Neural Engine) acceleration — Whisper STT only.
                if downloads.coreMLAvailable(model) { coreMLControl(model) }
                // Select (use this model)
                Button { select(model.id) } label: {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.ody(size: 20))
                        .foregroundStyle(selected ? theme.green : theme.secondaryText)
                }
                .buttonStyle(.borderless)
                // Delete
                Button(role: .destructive) { downloads.delete(model) } label: {
                    Image(systemName: "trash").foregroundStyle(theme.accent)
                }
                .buttonStyle(.borderless)
            }
        } else {
            Button { downloads.download(model) } label: {
                Image(systemName: "arrow.down.circle").font(.ody(size: 20)).foregroundStyle(theme.accent)
            }
            .buttonStyle(.borderless)
        }
    }
}

/// Edit the house rules auto-applied to every persona's system prompt.
private struct HouseRulesView: View {
    @Environment(\.theme) private var theme
    @AppStorage("persona.houseRules") private var rules = Persona.defaultHouseRules

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Estas regras entram automaticamente no prompt de TODA persona — você não precisa repeti-las em cada uma. Uma por linha.")
                    .font(.ody(size: 12, design: .monospaced)).foregroundStyle(theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                TextEditor(text: $rules)
                    .font(.ody(.subheadline, design: .monospaced)).foregroundStyle(theme.fg)
                    .scrollContentBackground(.hidden).padding(8).frame(minHeight: 220)
                    .background(theme.panel, in: RoundedRectangle(cornerRadius: 10))
                Button { rules = Persona.defaultHouseRules } label: {
                    Label("Restaurar padrão", systemImage: "arrow.uturn.backward")
                        .font(.ody(.subheadline, design: .monospaced)).foregroundStyle(theme.accent)
                }
            }
            .padding(16)
        }
        .background(theme.bg.ignoresSafeArea())
        .navigationTitle("Regras base")
        .inlineNavTitle()
    }
}
