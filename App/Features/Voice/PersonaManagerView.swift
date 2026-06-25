import SwiftUI

/// Manage personas: your own list (edit/delete/new) plus ready-made templates you
/// can add with one tap. The 18+ pack only shows when unlocked in Settings.
struct PersonaManagerView: View {
    @ObservedObject var personas: PersonaStore
    let app: AppState

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var adultUnlocked = Persona.adultUnlocked

    private var templates: [PersonaTemplate] {
        Persona.templates.filter { !$0.adult || adultUnlocked }
    }
    /// Hide the user's own 18+ personas while the 18+ pack is locked.
    private var visiblePersonas: [Persona] {
        personas.personas.filter { !$0.adult || adultUnlocked }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(visiblePersonas) { p in
                        NavigationLink {
                            PersonaEditorView(personas: personas, app: app, editing: p)
                        } label: { personaRow(p) }
                        .listRowBackground(theme.panel.opacity(0.4))
                    }
                    .onDelete { idx in idx.map { visiblePersonas[$0].id }.forEach { personas.delete($0) } }
                    NavigationLink {
                        PersonaEditorView(personas: personas, app: app, editing: nil)
                    } label: {
                        Label("Nova persona", systemImage: "plus")
                            .font(.ody(.subheadline, design: .monospaced)).foregroundStyle(theme.accent)
                    }
                    .listRowBackground(theme.panel.opacity(0.4))
                } header: {
                    Text("MINHAS PERSONAS").foregroundStyle(theme.secondaryText)
                }

                Section {
                    ForEach(templates) { t in
                        Button { add(t) } label: { templateRow(t) }
                            .listRowBackground(theme.panel.opacity(0.4))
                    }
                } header: {
                    Text("MODELOS PRONTOS").foregroundStyle(theme.secondaryText)
                } footer: {
                    if !adultUnlocked {
                        Text("Personas 18+ ficam disponíveis ao liberar em Ajustes › Voz e modelos.")
                            .font(.ody(size: 10, design: .monospaced)).foregroundStyle(theme.secondaryText)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(theme.bg.ignoresSafeArea())
            .navigationTitle("Personas")
            .inlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar") { dismiss() }.foregroundStyle(theme.accent)
                }
            }
        }
        .tint(theme.accent)
        .onAppear { adultUnlocked = Persona.adultUnlocked }
    }

    private func add(_ t: PersonaTemplate) {
        var p = t.persona
        p.id = "p-\(UUID().uuidString.prefix(8))"     // a fresh, editable copy
        personas.upsert(p)                            // adds + makes it active
    }

    private func personaRow(_ p: Persona) -> some View {
        HStack(spacing: 10) {
            Image(systemName: p.id == personas.selectedID ? "largecircle.fill.circle" : "circle")
                .foregroundStyle(p.id == personas.selectedID ? theme.accent : theme.secondaryText)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.name).font(.ody(.subheadline, design: .monospaced)).foregroundStyle(theme.fg)
                Text(p.systemPrompt).font(.ody(size: 10, design: .monospaced))
                    .foregroundStyle(theme.secondaryText).lineLimit(1)
            }
            Spacer()
            if p.adult { badge18 }
        }
    }

    private var badge18: some View {
        Text("18+").font(.ody(size: 9, design: .monospaced)).foregroundStyle(.pink)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(.pink, lineWidth: 1))
    }

    private func templateRow(_ t: PersonaTemplate) -> some View {
        HStack(spacing: 10) {
            Image(systemName: t.adult ? "heart.fill" : "plus.circle")
                .foregroundStyle(t.adult ? .pink : theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(t.persona.name).font(.ody(.subheadline, design: .monospaced)).foregroundStyle(theme.fg)
                Text(t.blurb).font(.ody(size: 10, design: .monospaced)).foregroundStyle(theme.secondaryText)
            }
            Spacer()
            if t.adult {
                Text("18+").font(.ody(size: 9, design: .monospaced)).foregroundStyle(.pink)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(.pink, lineWidth: 1))
            }
        }
    }
}
