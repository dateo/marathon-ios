import SwiftUI

/// The stack's containers: state, image freshness, config drift; check,
/// update, restart, logs, apply (run by the host worker).
struct ContainersView: View {
    @Environment(AppModel.self) private var model
    @State private var data: ContainersResponse?
    @State private var error: String?
    @State private var openJob: String?
    @State private var confirm: (title: String, body: JSONValue)?

    private var report: HostReport? { data?.report }
    private var connected: Bool { data?.worker?.connected ?? false }

    var body: some View {
        List {
            if data != nil, !connected {
                Section { Label("No host worker is connected. Run `stackctl serve` (or open stackctl) on the host.", systemImage: "bolt.horizontal.circle")
                    .foregroundStyle(.orange).font(.callout) }
            }
            if let error { Section { Text(error).foregroundStyle(.red).font(.callout) } }
            if let r = report {
                Section {
                    LabeledContent("Host", value: r.host ?? "—")
                    if let c = r.claude {
                        LabeledContent("Claude Code", value: [c.installed, c.latest.map { "latest \($0)" }].compactMap { $0 }.joined(separator: " · "))
                    }
                    LabeledContent("Checked", value: r.checking == true ? "Checking…" : Format.relative(r.checkedAt))
                    if let e = r.error, !e.isEmpty { Text(e).foregroundStyle(.red).font(.caption) }
                }
                Section("Services") {
                    ForEach(r.services ?? []) { s in
                        ServiceRow(service: s)
                            .contextMenu { serviceMenu(s) }
                            .swipeActions {
                                Button("Restart") { ask("Restart \(s.name)?", ["action": "restart", "service": .string(s.name)]) }.tint(.orange)
                                if s.needsUpdate || s.buildable == true {
                                    Button("Update") { ask("Update \(s.name)?", ["action": "update", "service": .string(s.name)]) }.tint(.blue)
                                }
                            }
                    }
                }
            }
            if let jobs = data?.jobs, !jobs.isEmpty {
                Section("Recent operations") {
                    ForEach(jobs, id: \.job.id) { row in
                        NavigationLink { JobLogView(jobId: row.job.id) } label: { JobStatusRow(job: row.job) }
                    }
                }
            }
        }
        .overlay { if data == nil, error == nil { ProgressView() } }
        .navigationTitle("Containers")
        .navigationDestination(isPresented: Binding(get: { openJob != nil }, set: { if !$0 { openJob = nil } })) {
            if let openJob { JobLogView(jobId: openJob) }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { Task { await start(["action": "check", "service": ""]) } } label: { Label("Check for updates", systemImage: "arrow.clockwise") }
                    Button { ask("Update all services that need it?", ["action": "update_all", "service": ""]) } label: { Label("Update all", systemImage: "arrow.down.circle") }
                    Button { ask("Apply the configuration (recreates changed services)?", ["action": "apply", "service": ""]) } label: { Label("Apply configuration", systemImage: "checkmark.seal") }
                } label: { Image(systemName: "ellipsis.circle") }
                .disabled(!connected)
            }
        }
        .confirmationDialog(confirm?.title ?? "", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
                            titleVisibility: .visible) {
            Button("Continue", role: .destructive) {
                if let b = confirm?.body { Task { await start(b) } }
            }
        } message: {
            Text("Sessions running in an agent that is restarted or recreated end.")
        }
        .refreshable { await load() }
        .polling(every: 5) { await load() }
    }

    @ViewBuilder private func serviceMenu(_ s: Service) -> some View {
        Button { Task { await start(["action": "logs", "service": .string(s.name)]) } } label: { Label("Logs", systemImage: "doc.text") }
        Button { ask("Restart \(s.name)?", ["action": "restart", "service": .string(s.name)]) } label: { Label("Restart", systemImage: "restart") }
        Button { ask("Update \(s.name)?", ["action": "update", "service": .string(s.name)]) } label: { Label("Update", systemImage: "arrow.down.circle") }
    }

    private func ask(_ title: String, _ body: JSONValue) { confirm = (title, body) }

    private func load() async {
        guard let client = model.client else { return }
        do {
            data = try await client.get("/api/containers", as: ContainersResponse.self)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func start(_ body: JSONValue) async {
        guard let client = model.client else { return }
        do {
            let j = try await HostJobs.start(client, body)
            openJob = j.id
            await load()
        } catch {
            self.error = error.localizedDescription
            Haptics.error()
        }
    }
}

struct ServiceRow: View {
    var service: Service

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: service.agent == true ? "person.crop.square" : "shippingbox")
                Text(service.name).font(.subheadline.weight(.medium))
                Spacer()
                badge(service.state)
            }
            HStack(spacing: 6) {
                badge(service.imageState)
                if service.config?.word != "—" { badge(service.config) }
                if service.orphan == true { Badge(text: "Not in compose", color: .gray) }
            }
            if let s = service.status, !s.isEmpty { Text(s).font(.caption2).foregroundStyle(.secondary) }
            ForEach(service.notes ?? [], id: \.self) { Text($0).font(.caption2).foregroundStyle(.secondary) }
            if let e = service.checkError, !e.isEmpty { Text(e).font(.caption2).foregroundStyle(.red) }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder private func badge(_ b: StatusBadge?) -> some View {
        if let b, let w = b.word, !w.isEmpty {
            Badge(text: [b.icon, w].compactMap { $0 }.joined(separator: " "), color: Self.color(b.tone))
        }
    }

    static func color(_ tone: String?) -> Color {
        switch tone {
        case "ok": return .green
        case "warn": return .orange
        case "err": return .red
        default: return .gray
        }
    }
}
