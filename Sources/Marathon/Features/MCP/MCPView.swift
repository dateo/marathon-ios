import SwiftUI

/// The stack's MCP servers and their status in every agent. Switching one on or
/// off saves the whole list (with its hash) through the host worker.
struct MCPView: View {
    @Environment(AppModel.self) private var model
    @State private var data: MCPResponse?
    @State private var error: String?
    @State private var job: HostJob?
    @State private var saving = false
    @State private var errorTitle = "Not saved."
    @State private var confirmRemove: RemoveTarget?

    private struct RemoveTarget: Identifiable {
        var agent: String
        var name: String
        var id: String { agent + "/" + name }
    }

    private var canEdit: Bool { data?.worker == true && data?.config != nil && (data?.config?.error ?? "").isEmpty }

    var body: some View {
        List {
            if let error, data != nil { Banner.error(errorTitle, error) { await load() }.listRowBackground(Color.clear).listRowSeparator(.hidden) }
            if let job { JobStatusRow(job: job).dateoRow() }
            if let older = data?.olderRelays, !older.isEmpty {
                Banner(tone: .warning, title: "\(older.joined(separator: ", ")) cannot report MCP servers yet.",
                       message: "Rebuild the agent image once (More › Containers › Update).")
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            if let servers = data?.config?.servers {
                Section {
                    ForEach(servers) { s in
                        Toggle(isOn: Binding(get: { s.enabled }, set: { on in Task { await save(s, enabled: on) } })) {
                            VStack(alignment: .leading, spacing: Dateo.space1) {
                                Text(s.name).dateoText(.label).foregroundStyle(Theme.fg)
                                Group {
                                    if let d = s.description { Text(d).dateoText(.caption) } else { Text(s.target).dateoText(.data) }
                                }
                                .foregroundStyle(Theme.fgSubtle).lineLimit(2)
                                statusLine(s)
                            }
                        }
                        .tint(Theme.brand)
                        .disabled(!canEdit || saving)
                    }
                } header: {
                    SectionHeader("Stack servers")
                } footer: {
                    if data?.worker != true {
                        Text("Switching servers on or off needs the stack's host service. Run stackctl serve on the stack's host.").dateoText(.caption).foregroundStyle(Theme.fgSubtle)
                    }
                }
                .dateoRow()
            }
            ForEach(data?.agents ?? []) { a in
                let own = (a.servers ?? []).filter { $0.source != "stack" }
                if !own.isEmpty || !(a.error ?? "").isEmpty || !(a.syncError ?? "").isEmpty {
                    Section {
                        if let e = a.error, !e.isEmpty {
                            Text("The agent's servers could not be read. \(Problem.plain(e))").dateoText(.caption).foregroundStyle(Theme.danger)
                        }
                        if let e = a.syncError, !e.isEmpty {
                            Text("The stack's servers are not in this agent yet. \(Problem.plain(e))").dateoText(.caption).foregroundStyle(Theme.warning)
                        }
                        ForEach(own, id: \.name) { s in
                            HStack(spacing: Dateo.space2) {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(s.name).dateoText(.table).foregroundStyle(Theme.fg)
                                    Text([s.source, s.target].compactMap { $0 }.joined(separator: " · "))
                                        .dateoText(.data).foregroundStyle(Theme.fgSubtle).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                                statusBadge(s.status ?? "unknown")
                                if s.source == "agent" {
                                    RowMenu(label: "Actions for \(s.name)") {
                                        Button(role: .destructive) { confirmRemove = RemoveTarget(agent: a.agent, name: s.name) } label: {
                                            Label("Remove", lucide: .trash2)
                                        }
                                    }
                                }
                            }
                            .swipeActions {
                                if s.source == "agent" {
                                    Button { confirmRemove = RemoveTarget(agent: a.agent, name: s.name) } label: { Label("Remove", lucide: .trash2) }
                                        .tint(Theme.danger)
                                }
                            }
                        }
                    } header: {
                        HStack(spacing: Dateo.space2) { AgentChip(agent: a.agent); Text("Own servers").dateoText(.label).foregroundStyle(Theme.fgMuted) }
                            .dateoHeader()
                    }
                    .dateoRow()
                }
            }
        }
        .dateoList()
        .overlay {
            if data == nil, let error {
                EmptyState(errorTitle: "The MCP servers could not be loaded", error: error) { await load() }
            } else if data == nil { LoadingSkeleton() }
            else if data != nil, (data?.config?.servers ?? []).isEmpty, (data?.agents ?? []).isEmpty {
                EmptyState(icon: .plug, title: "No MCP servers in the list", message: "Add servers in stackctl or on the web; every agent gets them within seconds.")
            }
        }
        .navigationTitle("MCP servers")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { Task { await check() } } label: { IconButtonLabel(icon: .refreshCw) }.accessibilityLabel("Check now")
            }.noGlass()
        }
        .confirmationDialog(confirmRemove.map { "Remove \u{201C}\($0.name)\u{201D} from \(model.agentName($0.agent))?" } ?? "",
                            isPresented: Binding(get: { confirmRemove != nil }, set: { if !$0 { confirmRemove = nil } }),
                            titleVisibility: .visible, presenting: confirmRemove) { t in
            Button("Remove server", role: .destructive) { Task { await remove(t.agent, t.name) } }
        } message: { _ in
            Text("The agent stops using this server. Add it again in the agent to use it again.")
        }
        .polling(every: 10) { await load() }
        .dateoScreen()
    }

    /// One badge per agent for a stack server: its status there.
    @ViewBuilder private func statusLine(_ s: MCPServer) -> some View {
        FlowLayout(spacing: Dateo.space1) {
            ForEach(data?.agents ?? []) { a in
                let st = a.servers?.first { $0.name == s.name && $0.source == "stack" }?.status
                    ?? (s.enabled ? "missing" : "off")
                HStack(spacing: Dateo.space1) {
                    AgentMarker(agent: a.agent, look: model.looks[a.agent], size: 10)
                    statusBadge(st)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(a.agent): \(label(st))")
            }
        }
    }

    private func statusBadge(_ st: String) -> some View { StatusBadge(word: label(st), tone: tone(st)) }

    private func label(_ st: String) -> String {
        switch st {
        case "connected": return "Connected"
        case "needs_auth": return "Needs sign-in"
        case "failed": return "Not connected"
        case "pending": return "Connecting…"
        case "disabled", "off": return "Off"
        case "missing": return "Missing"
        default: return "Unknown"
        }
    }

    private func tone(_ st: String) -> Tone {
        switch st {
        case "connected": return .success
        case "needs_auth", "pending", "missing": return .warning
        case "failed": return .danger
        default: return .neutral
        }
    }

    private func load() async {
        guard let client = model.client else { return }
        do {
            data = try await client.get("/api/mcp", as: MCPResponse.self)
            error = nil
        } catch {
            if (error as? BrokerError)?.isUnauthorized == true { model.sessionEnded(); return }
            errorTitle = "The MCP servers could not be updated."
            self.error = error.localizedDescription
        }
    }

    private func save(_ server: MCPServer, enabled: Bool) async {
        guard let client = model.client, let cfg = data?.config, let servers = cfg.servers else { return }
        saving = true
        defer { saving = false }
        let list = servers.map { $0.name == server.name ? $0.with(enabled: enabled) : $0 }
        do {
            let body: JSONValue = ["servers": .array(list.map(\.raw)), "hash": .string(cfg.hash ?? "")]
            let j = try await HostJobs.start(client, body, path: "/api/mcp/save")
            job = j
            job = try await HostJobs.wait(client, j.id, timeout: 60)
            Haptics.success()
        } catch {
            errorTitle = "Not saved."
            self.error = error.localizedDescription
            Haptics.error()
        }
        await load()
    }

    private func check() async {
        do {
            try await model.client?.post("/api/mcp/check", JSONValue.object([:]))
            Haptics.success()
        } catch {
            errorTitle = "The servers were not checked."
            self.error = error.localizedDescription
        }
    }

    private func remove(_ agent: String, _ name: String) async {
        do {
            try await model.client?.post("/api/mcp/remove", ["agent": agent, "name": name])
            await load()
        } catch {
            errorTitle = "The server was not removed."
            self.error = error.localizedDescription
        }
    }
}
