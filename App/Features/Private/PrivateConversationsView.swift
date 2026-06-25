import SwiftUI

/// The private conversations list — only reached after Face ID (the caller runs
/// `PrivateVault.shared.unlock()` first; this view just renders what's unlocked).
struct PrivateConversationsView: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var vault = PrivateVault.shared

    var body: some View {
        NavigationStack {
            ZStack {
                theme.bg.ignoresSafeArea()
                if vault.records.isEmpty {
                    Text("Nenhuma conversa privada ainda.")
                        .font(.ody(.subheadline, design: .monospaced))
                        .foregroundStyle(theme.secondaryText)
                } else {
                    List {
                        ForEach(vault.records) { rec in
                            NavigationLink { PrivateRecordView(record: rec) } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(rec.title).font(.ody(.subheadline, design: .monospaced))
                                        .foregroundStyle(theme.fg).lineLimit(1)
                                    Text(RelativeDate.string(rec.at.timeIntervalSince1970))
                                        .font(.ody(size: 10, design: .monospaced)).foregroundStyle(theme.secondaryText)
                                }
                            }
                            .listRowBackground(theme.bg)
                        }
                        .onDelete { idx in idx.map { vault.records[$0].id }.forEach { vault.delete($0) } }
                    }
                    .listStyle(.plain).scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Conversas privadas")
            .inlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar") { dismiss() }.foregroundStyle(theme.accent)
                }
            }
        }
        .tint(theme.accent)
    }
}

private struct PrivateRecordView: View {
    let record: PrivateVault.Record
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(record.lines.enumerated()), id: \.offset) { _, line in
                    let isUser = line.role == "user"
                    HStack {
                        if isUser { Spacer(minLength: 40) }
                        Text(line.text)
                            .font(.ody(.subheadline, design: .monospaced)).foregroundStyle(theme.fg)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(isUser ? theme.userBubble : theme.aiBubble,
                                        in: RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.border, lineWidth: 1))
                        if !isUser { Spacer(minLength: 40) }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(theme.bg.ignoresSafeArea())
        .navigationTitle(record.title)
        .inlineNavTitle()
    }
}
