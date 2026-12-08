import SwiftUI

/// The stack's containers: state, image freshness and configuration, with the
/// operations the host worker runs (check, update, restart, logs, apply).
struct ContainersView: View {
    @Environment(AppModel.self) private var model
    @State private var data: ContainersResponse?
    @State private var error: String?
    @State private var errorTitle = "The containers could not be loaded."
    @State private var openJob: String?
    @State private var confirm: Confirm?

    struct Confirm: Identifiable {
        var id: String { title }
        var title: String
        var action: String
        var body: JSONValue
    }

    private var report: HostReport? { data?.report }
    private var connected: Bool { data?.worker?.connected ?? false }

    var body: some View {
        List {
            if data != nil, !connected {
                Banner(tone: .warning, title: "The stack's host service is not running.",
                       message: "Run stackctl serve on the stack's host (or open stackctl) to see and change the containers.")
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            if let error {
                Banner.error(errorTitle, error) { await load() }.listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            Section {
                LocalModelCard()
            }
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets())
            if let r = report {
                Section {
                    LabeledContent { Text(r.host ?? "—").dateoText(.data) } label: { Text("Host").dateoText(.label) }
                    if let c = r.cli {
                        LabeledContent {
                            Text([c.installed, c.latest.map { "latest \($0)" }].compactMap { $0 }.joined(separator: " · ")).dateoText(.data)
                        } label: { Text("Agent CLI").dateoText(.label) }
                    }
                    LabeledContent {
                        Text(r.checking == true ? "Checking…" : Format.relative(r.checkedAt)).dateoText(.table)
                    } label: { Text("Checked").dateoText(.label) }
                    if let e = r.error, !e.isEmpty { Text("The last check failed. \(Problem.plain(e))").dateoText(.caption).foregroundStyle(Theme.danger) }
                }
                .dateoRow()
                Section {
                    ForEach(r.services ?? []) { s in
                        HStack(spacing: Dateo.space2) {
                            ServiceRow(service: s)
                            RowMenu(label: "Actions for \(s.name)") { serviceMenu(s) }
                        }
                            .contextMenu { serviceMenu(s) }
                            .swipeActions {
                                Button { ask("Restart \(s.name)?", "Restart \(s.name)", ["action": "restart", "service": .string(s.name)]) } label: {
                                    Label("Restart", lucide: .rotateCw)
                                }
                                .tint(Theme.warning)
                                if s.needsUpdate || s.buildable == true {
                                    Button { ask("Update \(s.name)?", "Update \(s.name)", ["action": "update", "service": .string(s.name)]) } label: {
                                        Label("Update", lucide: .refreshCw)
                                    }
                                    .tint(Theme.brand)
                                }
                            }
                    }
                } header: { SectionHeader("Services") }
                .dateoRow()
            }
            if let jobs = data?.jobs, !jobs.isEmpty {
                Section {
                    ForEach(jobs, id: \.job.id) { row in
                        NavigationLink { JobLogView(jobId: row.job.id) } label: { JobStatusRow(job: row.job) }
                    }
                } header: { SectionHeader("Recent operations") }
                .dateoRow()
            }
        }
        .dateoList()
        .overlay {
            if data == nil, let error {
                EmptyState(errorTitle: "The containers could not be loaded", error: error) { await load() }
            } else if data == nil { LoadingSkeleton() }
            else if data != nil, report == nil {
                EmptyState(icon: .server, title: "No containers to show yet", message: "Run stackctl serve on the stack's host; the containers appear within seconds.")
            }
        }
        .navigationTitle("Containers")
        .navigationDestination(isPresented: Binding(get: { openJob != nil }, set: { if !$0 { openJob = nil } })) {
            if let openJob { JobLogView(jobId: openJob) }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { Task { await start(["action": "check", "service": ""]) } } label: { Label("Check for updates", lucide: .refreshCw) }
                    Button { ask("Update every service that needs it?", "Update all", ["action": "update_all", "service": ""]) } label: {
                        Label("Update all", lucide: .rotateCw)
                    }
                    Button { ask("Apply the configuration?", "Apply configuration", ["action": "apply", "service": ""]) } label: {
                        Label("Apply configuration", lucide: .settings2)
                    }
                } label: { IconButtonLabel(icon: .ellipsis) }
                .disabled(!connected)
                .accessibilityLabel("Stack operations")
            }.noGlass()
        }
        .confirmationDialog(confirm?.title ?? "", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
                            titleVisibility: .visible, presenting: confirm) { c in
            Button(c.action, role: .destructive) { Task { await start(c.body) } }
        } message: { _ in
            Text("Sessions running in a recreated or restarted agent container end. Requests waiting in it go away.")
        }
        .refreshable { await load() }
        .polling(every: 5) { await load() }
        .dateoScreen()
    }

    @ViewBuilder private func serviceMenu(_ s: Service) -> some View {
        Button { Task { await start(["action": "logs", "service": .string(s.name)]) } } label: { Label("Show logs", lucide: .fileText) }
        Button { ask("Restart \(s.name)?", "Restart \(s.name)", ["action": "restart", "service": .string(s.name)]) } label: { Label("Restart", lucide: .rotateCw) }
        Button { ask("Update \(s.name)?", "Update \(s.name)", ["action": "update", "service": .string(s.name)]) } label: { Label("Update", lucide: .refreshCw) }
    }

    private func ask(_ title: String, _ action: String, _ body: JSONValue) { confirm = Confirm(title: title, action: action, body: body) }

    private func load() async {
        guard let client = model.client else { return }
        do {
            data = try await client.get("/api/containers", as: ContainersResponse.self)
            error = nil
        } catch {
            if (error as? BrokerError)?.isUnauthorized == true { model.sessionEnded(); return }
            errorTitle = "The containers could not be loaded."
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
            errorTitle = "The operation was not started."
            self.error = error.localizedDescription
            Haptics.error()
        }
    }
}

struct ServiceRow: View {
    var service: Service

    var body: some View {
        VStack(alignment: .leading, spacing: Dateo.space2) {
            HStack(spacing: Dateo.space2) {
                if service.agent == true { AgentChip(agent: service.name) } else {
                    IconView(.container, size: 16).foregroundStyle(Theme.fgMuted)
                    Text(service.name).dateoText(.label).foregroundStyle(Theme.fg)
                }
                Spacer(minLength: 0)
                badge(service.state)
            }
            FlowLayout(spacing: Dateo.space2) {
                badge(service.imageState)
                if service.config?.word != "—" { badge(service.config) }
                if service.orphan == true { StatusBadge(word: "Not in compose", tone: .neutral) }
            }
            if let s = service.status, !s.isEmpty { Text(s).dateoText(.caption).foregroundStyle(Theme.fgSubtle) }
            ForEach(service.notes ?? [], id: \.self) { Text($0).dateoText(.caption).foregroundStyle(Theme.fgMuted) }
            if let e = service.checkError, !e.isEmpty { Text(e).dateoText(.caption).foregroundStyle(Theme.danger) }
        }
        .padding(.vertical, Dateo.space1)
    }

    @ViewBuilder private func badge(_ b: HostBadge?) -> some View {
        if let b, let w = b.word, !w.isEmpty {
            StatusBadge(word: w, tone: Self.tone(b.tone))
        }
    }

    static func tone(_ t: String?) -> Tone {
        switch t {
        case "ok": return .success
        case "warn": return .warning
        case "err": return .danger
        default: return .neutral
        }
    }
}
