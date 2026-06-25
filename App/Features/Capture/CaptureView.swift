import SwiftUI
import OpenWebUIKit

/// Ambient capture screen — listen continuously, watch the transcript build up,
/// then stop to extract the ideas and save them as a Note.
struct CaptureView: View {
    let app: AppState
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @StateObject private var session: CaptureSession

    init(app: AppState) {
        self.app = app
        _session = StateObject(wrappedValue: CaptureSession(client: app.client,
                                                            completions: app.completions,
                                                            models: app.models))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.bg.ignoresSafeArea()
                if theme.backdrop { ThemeBackdrop(theme: theme) }
                VStack(spacing: 0) {
                    transcript
                    Spacer(minLength: 8)
                    statusLine
                    controlButton
                }
                .padding(16)
            }
            .navigationTitle("Captura")
            .inlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar") { if session.active { session.finish() }; dismiss() }
                        .foregroundStyle(theme.accent)
                }
            }
        }
        .tint(theme.accent)
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if session.lines.isEmpty && session.live.isEmpty {
                        Text("Toque em começar e fale à vontade — eu capturo suas ideias enquanto você faz outra coisa. No fim, salvo um resumo em Notas.")
                            .font(.ody(.subheadline, design: .monospaced))
                            .foregroundStyle(theme.secondaryText)
                            .padding(.top, 40)
                    }
                    ForEach(Array(session.lines.enumerated()), id: \.offset) { _, line in
                        Text("• " + line)
                            .font(.ody(.subheadline, design: .monospaced)).foregroundStyle(theme.fg)
                    }
                    if !session.live.isEmpty {
                        Text("• " + session.live)
                            .font(.ody(.subheadline, design: .monospaced)).foregroundStyle(theme.secondaryText)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
            }
            .onChange(of: session.lines.count) { _, _ in withAnimation { proxy.scrollTo("bottom") } }
            .onChange(of: session.live) { _, _ in proxy.scrollTo("bottom") }
        }
    }

    private var statusLine: some View {
        Text(status)
            .font(.ody(.subheadline, design: .monospaced))
            .foregroundStyle(session.savedTitle != nil ? theme.green : theme.secondaryText)
            .padding(.vertical, 10).multilineTextAlignment(.center)
    }

    private var status: String {
        if let e = session.error { return e }
        if let t = session.savedTitle { return "Salvo em Notas: \(t)" }
        switch session.phase {
        case .idle: return session.lines.isEmpty ? "Pronto pra ouvir" : "Pausado (\(session.lines.count) trechos)"
        case .listening: return "Ouvindo…"
        case .saving: return "Salvando ideias…"
        }
    }

    private var controlButton: some View {
        Button { session.toggle() } label: {
            HStack(spacing: 8) {
                if session.phase == .saving { ProgressView().tint(.white) }
                else { Image(systemName: session.active ? "stop.fill" : "ear.fill") }
                Text(session.active ? "Parar e salvar" : "Começar a ouvir")
                    .font(.ody(.headline, design: .monospaced))
            }
            .frame(maxWidth: .infinity).padding(.vertical, 15)
            .background(session.active ? theme.panel : theme.accent, in: RoundedRectangle(cornerRadius: 14))
            .foregroundStyle(session.active ? theme.accent : .white)
            .overlay(RoundedRectangle(cornerRadius: 14)
                .stroke(session.active ? theme.accent : .clear, lineWidth: 1))
        }
        .disabled(session.phase == .saving)
    }
}
