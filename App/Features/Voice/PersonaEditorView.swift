import SwiftUI
import OpenWebUIKit

/// Create or edit a persona. Besides the raw fields, it has an **AI helper**: you
/// describe the personality in plain words ("uma namorada carinhosa que adora
/// games") and the model writes a polished system prompt — same idea as the image
/// prompt helper. Pushed inside the manager's NavigationStack; "Salvar" pops.
struct PersonaEditorView: View {
    let personas: PersonaStore
    let app: AppState
    let editing: Persona?            // nil = new persona

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var prompt: String
    @State private var voice: String?
    @State private var model: String?
    @State private var adult: Bool
    @State private var desc = ""                 // plain-words brief for the AI helper
    @State private var generating = false
    @State private var voices: [OWVoice] = ["alloy", "echo", "fable", "onyx", "nova", "shimmer"]
        .map { OWVoice(id: $0, name: $0) }
    private let id: String

    init(personas: PersonaStore, app: AppState, editing: Persona?) {
        self.personas = personas
        self.app = app
        self.editing = editing
        self.id = editing?.id ?? "p-\(UUID().uuidString.prefix(8))"
        _name = State(initialValue: editing?.name ?? "")
        _prompt = State(initialValue: editing?.systemPrompt ?? "")
        _voice = State(initialValue: editing?.voice)
        _model = State(initialValue: editing?.model)
        _adult = State(initialValue: editing?.adult ?? false)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                field("NOME") {
                    TextField("Ex.: Aurora", text: $name)
                        .textFieldStyle(.plain)
                        .font(.ody(.body, design: .monospaced)).foregroundStyle(theme.fg)
                        .padding(12).background(theme.panel, in: RoundedRectangle(cornerRadius: 10))
                }

                aiHelper

                field("PERSONALIDADE (SYSTEM PROMPT)") {
                    ZStack(alignment: .topLeading) {
                        if prompt.isEmpty {
                            Text("Você é… — como ela fala, o tom, o estilo.")
                                .font(.ody(.subheadline, design: .monospaced))
                                .foregroundStyle(theme.secondaryText).padding(16)
                        }
                        TextEditor(text: $prompt)
                            .font(.ody(.subheadline, design: .monospaced)).foregroundStyle(theme.fg)
                            .scrollContentBackground(.hidden).padding(8).frame(minHeight: 140)
                    }
                    .background(theme.panel, in: RoundedRectangle(cornerRadius: 10))
                }

                Label("Regras base (sem emojis, sempre em português, não inventar palavras…) já entram automaticamente em toda persona — não precisa repetir aqui. Edite em Ajustes › Voz e modelos.", systemImage: "checkmark.shield")
                    .font(.ody(size: 11, design: .monospaced)).foregroundStyle(theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                field("VOZ") {
                    Picker("Voz", selection: $voice) {
                        Text("Padrão").tag(String?.none)
                        ForEach(voices) { v in Text(v.name).tag(String?.some(v.id)) }
                    }
                    .pickerStyle(.menu).tint(theme.accent)
                }

                if !app.models.isEmpty {
                    field("MODELO (OPCIONAL)") {
                        Picker("Modelo", selection: $model) {
                            Text("Padrão").tag(String?.none)
                            ForEach(app.models, id: \.id) { m in Text(m.name ?? m.id).tag(String?.some(m.id)) }
                        }
                        .pickerStyle(.menu).tint(theme.accent)
                    }
                }

                field("CONTEÚDO") {
                    Toggle(isOn: $adult) {
                        HStack(spacing: 6) {
                            Image(systemName: adult ? "heart.fill" : "heart")
                            Text("É +18?").font(.ody(.body, design: .monospaced))
                        }.foregroundStyle(adult ? .pink : theme.fg)
                    }
                    .tint(.pink)
                    if adult {
                        Text("A persona fica marcada como adulta (selo 18+), só aparece com o 18+ liberado nas Configurações, e ganha um contexto fixo de conteúdo adulto consensual. Funciona melhor com um modelo local sem censura — modelos hospedados/alinhados podem recusar mesmo assim.")
                            .font(.ody(size: 11, design: .monospaced)).foregroundStyle(theme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if editing != nil && personas.personas.count > 1 {
                    Button(role: .destructive) {
                        if let e = editing { personas.delete(e.id) }; dismiss()
                    } label: {
                        Label("Excluir persona", systemImage: "trash")
                            .font(.ody(.subheadline, design: .monospaced))
                    }
                    .tint(.red).padding(.top, 4)
                }
            }
            .padding(16)
        }
        .background(theme.bg.ignoresSafeArea())
        .navigationTitle(editing == nil ? "Nova persona" : name.isEmpty ? "Persona" : name)
        .inlineNavTitle()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Salvar") { save() }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty
                              || prompt.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .task {
            let v = await app.client.audioVoices()
            if !v.isEmpty { voices = v }
        }
    }

    // MARK: - AI helper

    private var aiHelper: some View {
        VStack(alignment: .leading, spacing: 8) {
            label("CRIAR COM IA")
            Text("Descreva a personalidade e eu escrevo o prompt pra você.")
                .font(.ody(size: 11, design: .monospaced)).foregroundStyle(theme.secondaryText)
            HStack(spacing: 8) {
                TextField("Ex.: comentarista de futebol empolgado", text: $desc)
                    .textFieldStyle(.plain)
                    .font(.ody(.subheadline, design: .monospaced)).foregroundStyle(theme.fg)
                    .padding(10).background(theme.panel, in: RoundedRectangle(cornerRadius: 10))
                Button { generate() } label: {
                    Group {
                        if generating { ProgressView().tint(.white) }
                        else { Image(systemName: "sparkles") }
                    }
                    .frame(width: 44, height: 40)
                    .background(theme.accent, in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(.white)
                }
                .disabled(generating || desc.trimmingCharacters(in: .whitespaces).isEmpty || app.models.isEmpty)
            }
        }
    }

    private func generate() {
        let d = desc.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !d.isEmpty, let m = model ?? app.models.first?.id else { return }
        generating = true; prompt = ""
        Task {
            let sys = """
            Você cria "system prompts" para a persona de um companheiro de voz. A partir da \
            descrição do usuário, escreva uma instrução em segunda pessoa começando com "Você é", \
            curta (2 a 4 frases), definindo o nome, o estilo e o tom de fala. Português do Brasil. \
            Responda apenas com o prompt, sem aspas nem preâmbulo.
            """
            let msgs = [OWChatMessageInput(role: "system", text: sys),
                        OWChatMessageInput(role: "user", text: d)]
            do {
                for try await u in app.completions.stream(model: m, messages: msgs) {
                    if case .textDelta(let t) = u { prompt += t }
                }
            } catch {}
            prompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
            generating = false
        }
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, !p.isEmpty else { return }
        personas.upsert(Persona(id: id, name: n, systemPrompt: p, voice: voice, model: model, adult: adult))
        dismiss()
    }

    // MARK: - Bits

    @ViewBuilder private func field<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) { label(t); c() }
    }
    private func label(_ t: String) -> some View {
        Text(t).font(.ody(size: 11, design: .monospaced)).foregroundStyle(theme.secondaryText)
            .kerning(0.5)
    }
}
