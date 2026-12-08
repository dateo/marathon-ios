import SwiftUI

/// An admin names an agent and picks its icon (`PUT /api/agents/look`), as on
/// the web UI's Agents page. An empty name goes back to `AGENT_N_LABEL` or the id.
struct AgentLookView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let agent: String

    @State private var name = ""
    @State private var icon = ""
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        let look = model.looks[agent]
        NavigationStack {
            Form {
                Section {
                    TextField(look?.from == "env" ? (look?.name ?? agent) : agent, text: $name)
                        .inputText()
                        .textInputAutocapitalization(.words)
                        .onChange(of: name) { _, v in if v.count > 40 { name = String(v.prefix(40)) } }
                } header: { SectionHeader("Name") } footer: {
                    Text(look?.from == "env" ? "Empty: \(look?.name ?? agent) (AGENT_N_LABEL in .env)." : "Empty: \(agent).")
                        .dateoText(.caption)
                }
                .dateoRow()
                Section {
                    choice("", "Colour") {
                        RoundedRectangle(cornerRadius: Theme.radiusSm).fill(Theme.agentColor(agent)).frame(width: 16, height: 16)
                    }
                    ForEach(AgentBrandIcon.allCases, id: \.self) { b in
                        choice(b.rawValue, b.title) { AgentBrandIconView(icon: b, size: 20) }
                    }
                } header: { SectionHeader("Icon") } footer: {
                    Text("Logos from Simple Icons; they belong to their brands and only say what the agent runs on.")
                        .dateoText(.caption)
                }
                .dateoRow()
                if let error {
                    Banner(tone: .danger, title: "Not saved.", message: Problem.sentence(error))
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
            }
            .dateoList()
            .navigationTitle("Name and icon of \(agent)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }.noGlass()
                ToolbarItem(placement: .confirmationAction) {
                    Button { Task { await save() } } label: {
                        if saving { IconView(.loaderCircle, size: 16, spinning: true) } else { Text("Save") }
                    }
                    .disabled(saving)
                }.noGlass()
            }
            .dateoScreen()
        }
        .onAppear {
            name = look?.from == "set" ? (look?.name ?? "") : ""
            icon = look?.icon ?? ""
        }
    }

    private func choice<M: View>(_ value: String, _ title: String, @ViewBuilder mark: () -> M) -> some View {
        Button { icon = value; Haptics.selection() } label: {
            HStack(spacing: Dateo.space3) {
                mark().frame(width: 24, height: 24)
                Text(title).dateoText(.body).foregroundStyle(Theme.fg)
                Spacer()
                if icon == value { IconView(.check, size: 16).foregroundStyle(Theme.brand) }
            }
            .frame(minHeight: Theme.targetTouch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(icon == value ? .isSelected : [])
    }

    private func save() async {
        saving = true
        error = nil
        defer { saving = false }
        do {
            try await model.client?.put("/api/agents/look", ["agent": agent, "name": name.trimmingCharacters(in: .whitespacesAndNewlines), "icon": icon])
            await model.refreshAgents()
            Haptics.success()
            dismiss()
        } catch {
            self.error = error.localizedDescription
            Haptics.error()
        }
    }
}

struct AgentLookTarget: Hashable, Identifiable {
    var agent: String
    var id: String { agent }
}
