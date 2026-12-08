import SwiftUI

/// All sessions, running and ended. Ended ones can be resumed or deleted (the
/// host worker does it).
struct SessionsView: View {
    @Environment(AppModel.self) private var model
    @State private var sessions: [StoredSession] = []
    @State private var activity: [String: SessionActivity] = [:]
    @State private var canRename: Set<String> = []
    @State private var renaming: RenameTarget?
    @State private var workerConnected = true
    @State private var errors: [String: String] = [:]
    @State private var error: String?
    @State private var search = ""
    @State private var agentFilter = ""
    @State private var runningOnly = false
    @State private var loaded = false
    @State private var job: HostJob?
    @State private var confirmDelete: StoredSession?
    @State private var chat: ChatTarget?

    private var agents: [String] { Array(Set(sessions.map(\.agent))).sorted() }

    private var shown: [StoredSession] {
        sessions.filter { s in
            (agentFilter.isEmpty || s.agent == agentFilter) && (!runningOnly || s.live != nil) &&
            (search.isEmpty || [s.label, s.cwd ?? "", s.gitBranch ?? "", s.agent].contains { $0.localizedCaseInsensitiveContains(search) })
        }
        .sorted { ($0.lastActivity ?? 0) > ($1.lastActivity ?? 0) }
    }

    var body: some View {
        List {
            if !workerConnected {
                Banner(tone: .warning, title: "Resume and delete are not available.",
                       message: "They need the stack's host service. Run stackctl serve on the stack's host.")
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            if let error, !sessions.isEmpty {
                Banner.error("The sessions could not be updated.", error) { await load() }.listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            ForEach(errors.sorted(by: { $0.key < $1.key }), id: \.key) { agent, msg in
                Banner(tone: .warning, title: "\(model.agentName(agent)) did not report its sessions.",
                       message: Problem.plain(msg) + " Its sessions show again when it reports.").listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            if let job { JobStatusRow(job: job).dateoRow() }
            Section {
                ForEach(shown, id: \.key) { s in
                    HStack(alignment: .top, spacing: 0) {
                        Button { chat = ChatTarget(agent: s.agent, session: s.id, title: s.label) } label: {
                            StoredSessionRow(session: s, state: state(of: s), step: activity["\(s.agent)/\(s.id)"]?.currentStep)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(s.id.isEmpty)
                        RowMenu(label: "Actions for \(s.label)") { actions(s) }
                    }
                    .swipeActions(edge: .leading) {
                        if canRenameSession(s) {
                            Button { renaming = RenameTarget(agent: s.agent, session: s.id, current: s.title ?? "") } label: {
                                Label("Rename", lucide: .pencil)
                            }
                            .tint(Theme.brand)
                        }
                    }
                    .swipeActions {
                        // A running session can be deleted once its turn has finished:
                        // the host service ends it first. Resume needs an ended one.
                        if canDelete(s) {
                            Button { confirmDelete = s } label: { Label("Delete", lucide: .trash2) }
                                .tint(Theme.danger)
                        }
                        if canResume(s) {
                            Button { Task { await run("session_resume", s) } } label: { Label("Resume", lucide: .play) }
                                .tint(Theme.brand)
                        }
                    }
                    .contextMenu { actions(s) }
                }
            }
            .dateoRow()
        }
        .dateoList()
        .safeAreaInset(edge: .top, spacing: 0) { SearchField(prompt: "Title, folder, branch…", text: $search) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Toggle("Running only", isOn: $runningOnly)
                    Picker("Agent", selection: $agentFilter) {
                        Text("All agents").tag("")
                        ForEach(agents, id: \.self) { Text(model.agentName($0)).tag($0) }
                    }
                } label: { IconButtonLabel(icon: .funnel) }
                .accessibilityLabel("Filter")
            }.noGlass()
        }
        .navigationDestination(item: $chat) { c in ChatView(agent: c.agent, session: c.session, title: c.title) }
        .overlay {
            if sessions.isEmpty, let error {
                EmptyState(errorTitle: "The sessions could not be loaded", error: error) { await load() }
            } else if !loaded {
                LoadingSkeleton()
            } else if shown.isEmpty {
                if sessions.isEmpty {
                    EmptyState(icon: .messagesSquare, title: "No sessions", message: "Sessions appear once an agent has run one.")
                } else {
                    EmptyState(icon: .funnel, title: "No sessions match", message: "Nothing matches the search and filters.") {
                        Button("Clear filters") { search = ""; agentFilter = ""; runningOnly = false }
                            .buttonStyle(DateoButtonStyle(role: .standard, fullWidth: false))
                    }
                }
            }
        }
        .confirmationDialog(confirmDelete.map { "Delete session \u{201C}\($0.label)\u{201D}?" } ?? "",
                            isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }),
                            titleVisibility: .visible, presenting: confirmDelete) { s in
            Button("Delete session", role: .destructive) { Task { await run("session_delete", s) } }
        } message: { s in
            Text((s.live != nil ? "The session is still running: it ends and its terminal window closes. " : "")
                 + "The session and its transcript are removed from \(model.agentName(s.agent)). This cannot be undone.")
        }
        .renameSession($renaming) { Task { await load() } }
        .navigationTitle("Sessions")
        .brandToolbar()
        .refreshable { await load() }
        .polling(every: 10) { await load() }
        .dateoScreen()
    }

    private func canRenameSession(_ s: StoredSession) -> Bool { !s.id.isEmpty && canRename.contains(s.agent) }
    private func canDelete(_ s: StoredSession) -> Bool { !s.id.isEmpty && workerConnected && !working(s) }
    private func canResume(_ s: StoredSession) -> Bool { s.live == nil && !s.id.isEmpty && workerConnected }

    /// The row's actions: in its ⋯ menu, on long-press, and as swipe shortcuts.
    @ViewBuilder private func actions(_ s: StoredSession) -> some View {
        if canRenameSession(s) {
            Button { renaming = RenameTarget(agent: s.agent, session: s.id, current: s.title ?? "") } label: { Label("Rename", lucide: .pencil) }
        }
        if canResume(s) {
            Button { Task { await run("session_resume", s) } } label: { Label("Resume", lucide: .play) }
        }
        if canDelete(s) {
            Button(role: .destructive) { confirmDelete = s } label: { Label("Delete", lucide: .trash2) }
        }
    }

    /// Running and working on a turn: the stack refuses to delete it.
    private func working(_ s: StoredSession) -> Bool {
        guard let live = s.live else { return false }
        return (activity["\(s.agent)/\(s.id)"]?.status ?? live.status) == "busy"
    }

    /// The state the web UI shows, merged from the agents' live activity.
    private func state(of s: StoredSession) -> KindBadge {
        let act = activity["\(s.agent)/\(s.id)"]
        if let w = act?.waiting, ["permission", "question", "ask", "dialog"].contains(w) {
            return KindBadge(word: "Needs you", tone: .warning, icon: .hand)
        }
        if s.live != nil, act?.waiting == "interrupted" { return KindBadge(word: "Interrupted", tone: .danger, icon: .unplug) }
        if s.live != nil, act?.waiting == "idle", let n = act?.waitingOpen, n > 0 {
            return KindBadge(word: n == 1 ? "1 open point" : "\(n) open points", tone: .warning, icon: .listChecks)
        }
        guard let live = s.live else { return KindBadge(word: "Ended", tone: .neutral) }
        if s.pending == true { return KindBadge(word: "New", tone: .info) }
        if act?.status == "waiting" { return KindBadge(word: "Needs you", tone: .warning, icon: .hand) }
        if (act?.status ?? live.status) == "busy" { return KindBadge(word: "Working", tone: .info, icon: .loaderCircle) }
        if (act?.shells ?? 0) > 0 { return KindBadge(word: "Background", tone: .info, icon: .hourglass) }
        return KindBadge(word: "Idle", tone: .success)
    }

    private func load() async {
        guard let client = model.client else { return }
        do {
            async let sessionsReq = client.get("/api/sessions", as: SessionsResponse.self)
            async let activityReq = client.get("/api/activity", as: ActivityResponse.self)
            let r = try await sessionsReq
            sessions = r.report?.sessions ?? []
            errors = r.report?.errors ?? [:]
            workerConnected = r.worker?.connected ?? false
            if let a = try? await activityReq {
                var map: [String: SessionActivity] = [:]
                for agent in a.agents { for s in agent.sessions ?? [] { map["\(agent.agent)/\(s.sessionId ?? "")"] = s } }
                activity = map
                canRename = Set(a.agents.filter { $0.has("rename") }.map(\.agent))
            }
            error = nil
        } catch {
            if (error as? BrokerError)?.isUnauthorized == true { model.sessionEnded(); return }
            self.error = error.localizedDescription
        }
        loaded = true
    }

    private func run(_ action: String, _ s: StoredSession) async {
        guard let client = model.client else { return }
        do {
            let j = try await HostJobs.start(client, ["action": .string(action), "service": .string(s.agent), "session": .string(s.id)])
            job = j
            job = try await HostJobs.wait(client, j.id)
            Haptics.success()
            await load()
        } catch {
            self.error = error.localizedDescription
            Haptics.error()
        }
    }
}

struct StoredSessionRow: View {
    var session: StoredSession
    var state: KindBadge
    var step: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: Dateo.space1) {
            HStack(spacing: Dateo.space2) {
                AgentChip(agent: session.agent)
                StatusBadge(word: state.word, tone: state.tone, icon: state.icon, spinning: state.word == "Working")
                Spacer(minLength: 0)
                Text(Format.relative(seconds: session.lastActivity)).dateoText(.caption).foregroundStyle(Theme.fgSubtle)
            }
            Text(session.label).dateoText(.label).foregroundStyle(Theme.fg).lineLimit(2)
            if let step { Text("Now: \(step)").dateoText(.caption, weight: 500).foregroundStyle(Theme.fg).lineLimit(2) }
            HStack(spacing: Dateo.space2) {
                Text(Format.folder(session.cwd ?? "")).dateoText(.data)
                if let b = session.gitBranch, !b.isEmpty {
                    HStack(spacing: Dateo.space1) { IconView(.gitBranch, size: 14); Text(b).dateoText(.data) }
                }
            }
            .foregroundStyle(Theme.fgSubtle).lineLimit(1)
            if let u = session.usage {
                Text("\(Format.tokens(Double((u.input ?? 0) + (u.cacheWrite ?? 0)))) in · \(Format.tokens(Double(u.output ?? 0))) out · \(Format.tokens(Double(u.cacheRead ?? 0))) cached")
                    .dateoText(.caption).foregroundStyle(Theme.fgSubtle).monospacedDigit()
            }
        }
        .padding(.vertical, Dateo.space1)
    }
}
