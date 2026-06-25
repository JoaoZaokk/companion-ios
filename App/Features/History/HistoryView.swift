import SwiftUI
import OpenWebUIKit

/// Past conversations (tap to resume by voice) + the captured **memory** (the
/// ideas/notes the companion has saved, i.e. the readable side of the RAG).
/// Private conversations live behind Face ID in their own screen, not here.
struct HistoryView: View {
    let app: AppState
    /// Resume a conversation: (chatID, messages, model).
    let onPick: (String?, [OWMessage], String?) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var tab = "chats"
    @State private var chats: [OWChatSummary] = []
    @State private var notes: [OWNote] = []
    @State private var loading = true
    @State private var loadError: String?
    @State private var opening: String?          // chat id being fetched to resume

    var body: some View {
        NavigationStack {
            ZStack {
                theme.bg.ignoresSafeArea()
                VStack(spacing: 0) {
                    Picker("", selection: $tab) {
                        Text("Conversas").tag("chats")
                        Text("Memória").tag("memory")
                    }
                    .pickerStyle(.segmented).padding(12)
                    content
                }
            }
            .navigationTitle("Histórico")
            .inlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar") { dismiss() }.foregroundStyle(theme.accent)
                }
            }
        }
        .tint(theme.accent)
        .task { await load() }
    }

    @ViewBuilder private var content: some View {
        if loading {
            Spacer(); ProgressView().tint(theme.accent); Spacer()
        } else if let loadError {
            VStack(spacing: 12) {
                Spacer()
                Text(loadError).font(.ody(.subheadline, design: .monospaced))
                    .foregroundStyle(theme.secondaryText).multilineTextAlignment(.center).padding(.horizontal, 24)
                Button("Tentar de novo") { Task { await load() } }.foregroundStyle(theme.accent)
                Spacer()
            }
        } else if tab == "chats" {
            if chats.isEmpty { empty("Nenhuma conversa salva ainda.") } else { chatsList }
        } else {
            if notes.isEmpty { empty("Nada na memória ainda.\nUse \"Capturar ideias\" pra eu guardar o que importa.") }
            else { notesList }
        }
    }

    private var chatsList: some View {
        List {
            ForEach(chats) { c in
                Button { open(c) } label: { row(c.title, c.updatedAt ?? c.createdAt, pinned: c.pinned, busy: opening == c.id, resumable: true) }
                    .listRowBackground(theme.panel.opacity(0.4))
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
    }

    private var notesList: some View {
        List {
            ForEach(notes) { n in
                NavigationLink { NoteDetailView(note: n) } label: {
                    row(n.title, n.updatedAt ?? n.createdAt, pinned: n.pinned, busy: false, resumable: false)
                }
                .listRowBackground(theme.panel.opacity(0.4))
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
    }

    private func row(_ title: String, _ date: Double?, pinned: Bool, busy: Bool, resumable: Bool) -> some View {
        HStack(spacing: 10) {
            if busy { ProgressView() }
            else if pinned { Image(systemName: "pin.fill").font(.ody(size: 11)).foregroundStyle(theme.accent) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.ody(.subheadline, design: .monospaced)).foregroundStyle(theme.fg).lineLimit(1)
                if let date {
                    Text(RelativeDate.string(date)).font(.ody(size: 10, design: .monospaced))
                        .foregroundStyle(theme.secondaryText)
                }
            }
            Spacer()
            if resumable && !busy {
                Image(systemName: "mic.circle").foregroundStyle(theme.accent)   // resume by voice
            }
        }
    }

    private func empty(_ msg: String) -> some View {
        VStack { Spacer()
            Text(msg).font(.ody(.subheadline, design: .monospaced)).foregroundStyle(theme.secondaryText)
                .multilineTextAlignment(.center).padding(.horizontal, 24)
            Spacer() }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Actions

    private func open(_ c: OWChatSummary) {
        guard opening == nil else { return }
        opening = c.id
        Task {
            do {
                let full = try await app.client.chat(c.id)
                opening = nil
                onPick(full.id, full.messages, full.models.first)
            } catch {
                opening = nil
                loadError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    private func load() async {
        loading = true; loadError = nil
        do {
            async let pinned = app.client.pinnedChats()
            async let recent = app.client.chats()
            async let ns = app.client.notes()
            let (p, r, n) = try await (pinned, recent, ns)
            var seen = Set<String>()
            chats = (p + r).filter { seen.insert($0.id).inserted }   // pinned first, then recent
            notes = n.sorted { ($0.updatedAt ?? 0) > ($1.updatedAt ?? 0) }
        } catch {
            loadError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
        loading = false
    }
}

/// Read-only view of a captured-memory note (markdown shown as-is).
private struct NoteDetailView: View {
    let note: OWNote
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            Text(note.markdown.isEmpty ? "(vazio)" : note.markdown)
                .font(.ody(.subheadline, design: .monospaced)).foregroundStyle(theme.fg)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading).padding(16)
        }
        .background(theme.bg.ignoresSafeArea())
        .navigationTitle(note.title)
        .inlineNavTitle()
    }
}
