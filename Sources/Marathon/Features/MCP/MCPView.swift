import SwiftUI

/// The stack's MCP servers and their status in every agent. Switching a
/// server on or off saves the whole list (with its hash) through the host worker.
struct MCPView: View {
    @Environment(AppModel.self) private var model
    @State private var data: MCPResponse?
    @State private var error: String?
    @State private var job: HostJob?
    @State private var saving = false

    private var canEdit: Bool { data?.worker == true && data?.config != nil && (data?.config?.error ?? "").isEmpty }

    var body: some View {
        List {
            if let error { Section { Text(error).foregroundStyle(.red).font(.callout) } }
            if let job { Section { JobStatusRow(job: job) } }
            if let older = data?.olderRelays, !older.isEmpty {
                Section { Text("\(older.joined(separator: ", ")) cannot report MCP servers yet: rebuild the agent image once.")
                    .font(.caption).foregroundStyle(.orange) }
            }
            if let servers = data?.config?.servers {
                Section {
                    ForEach(servers) { s in
                        Toggle(isOn: Binding(get: { s.enabled }, set: { on in Task { await save(s, enabled: on) } })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.name).font(.subheadline.weight(.medium))
                                Text(s.description ?? s.target).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                statusLine(s)
                            }
                        }
                        .disabled(!canEdit || saving)
                    }
                } header: {
                    Text("Stack servers")
                } footer: {
                    if data?.worker != true { Text("Editing needs the host worker (stackctl serve).") }
                }
            }
            ForEach(data?.agents ?? []) { a in
                let own = (a.servers ?? []).filter { $0.source != "stack" }
                if !own.isEmpty || !(a.error ?? "").isEmpty || !(a.syncError ?? "").isEmpty {
                    Section("\(a.agent): own servers") {
                        if let e = a.error, !e.isEmpty { Text(e).font(.caption).foregroundStyle(.red) }
                        if let e = a.syncError, !e.isEmpty { Text(e).font(.caption).foregroundStyle(.orange) }
                        ForEach(own, id: \.name) { s in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(s.name).font(.subheadline)
                                    Text([s.source, s.target].compactMap { $0 }.joined(separator: " · ")).font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                statusBadge(s.status)
                            }
                            .swipeActions {
                                if s.source == "agent" {
                                    Button("Remove", role: .destructive) { Task { await remove(a.agent, s.name) } }
                                }
                            }
                        }
                    }
                }
            }
        }
        .overlay { if data == nil, error == nil { ProgressView() } }
        .navigationTitle("MCP servers")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { Task { await check() } } label: { Image(systemName: "arrow.clockwise") }.accessibilityLabel("Check now")
            }
        }
        .refreshable { await load() }
        .polling(every: 10) { await load() }
    }

    /// One badge per agent for a stack server: its status there.
    @ViewBuilder private func statusLine(_ s: MCPServer) -> some View {
        FlowLayout(spacing: 4) {
            ForEach(data?.agents ?? []) { a in
                let st = a.servers?.first { $0.name == s.name && $0.source == "stack" }?.status
                    ?? (s.enabled ? "missing" : "off")
                Badge(text: "\(a.agent): \(label(st))", color: color(st))
            }
        }
    }

    private func statusBadge(_ st: String?) -> some View { Badge(text: label(st ?? "unknown"), color: color(st ?? "")) }

    private func label(_ st: String) -> String { st == "needs_auth" ? "needs sign-in" : st }

    private func color(_ st: String) -> Color {
        switch st {
        case "connected": return .green
        case "needs_auth", "pending", "missing": return .orange
        case "failed": return .red
        default: return .gray
        }
    }

    private func load() async {
        guard let client = model.client else { return }
        do {
            data = try await client.get("/api/mcp", as: MCPResponse.self)
            error = nil
        } catch {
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
            self.error = error.localizedDescription
        }
    }

    private func remove(_ agent: String, _ name: String) async {
        do {
            try await model.client?.post("/api/mcp/remove", ["agent": agent, "name": name])
            await load()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
