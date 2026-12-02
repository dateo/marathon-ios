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
                Banner(tone: .warning, title: "No host worker is connected.",
                       message: "Resume and delete need stackctl serve (or stackctl) running on the host.")
                    .listRowBackground(Color.clear)
            }
            if let error {
                Banner(tone: .danger, title: "Sessions could not be loaded.", message: error).listRowBackground(Color.clear)
            }
            ForEach(errors.sorted(by: { $0.key < $1.key }), id: \.key) { agent, msg in
                Banner(tone: .warning, title: "\(agent) did not report its sessions.", message: msg).listRowBackground(Color.clear)
            }
            if let job { JobStatusRow(job: job).dateoRow() }
            Section {
                ForEach(shown, id: \.key) { s in
                    NavigationLink {
                        ChatView(agent: s.agent, session: s.id, title: s.label)
                    } label: {
                        StoredSessionRow(session: s, state: state(of: s), step: activity["\(s.agent)/\(s.id)"]?.currentStep)
                    }
                    .disabled(s.id.isEmpty)
                    .swipeActions(edge: .leading) {
                        if !s.id.isEmpty, canRename.contains(s.agent) {
                            Button { renaming = RenameTarget(agent: s.agent, session: s.id, current: s.title ?? "") } label: {
                                Label("Rename", lucide: .pencil)
                            }
                            .tint(Theme.brand)
                        }
                    }
                    .swipeActions {
                        // A running session can be deleted once its turn has finished:
                        // the host worker ends it first. Resume needs an ended one.
                        if !s.id.isEmpty, workerConnected, !working(s) {
                            Button(role: .destructive) { confirmDelete = s } label: { Label("Delete", lucide: .trash2) }
                                .tint(Theme.danger)
                        }
                        if s.live == nil, !s.id.isEmpty, workerConnected {
                            Button { Task { await run("session_resume", s) } } label: { Label("Resume", lucide: .play) }
                                .tint(Theme.brand)
                        }
                    }
                }
            }
            .dateoRow()
        }
        .dateoList()
        .searchable(text: $search, prompt: "Title, folder, branch…")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Toggle("Running only", isOn: $runningOnly)
                    Picker("Agent", selection: $agentFilter) {
                        Text("All agents").tag("")
                        ForEach(agents, id: \.self) { Text($0).tag($0) }
                    }
                } label: { IconView(.funnel, size: 20) }
                .accessibilityLabel("Filter")
            }
        }
        .overlay {
            if !loaded { IconView(.loaderCircle, size: 24, spinning: true).foregroundStyle(Theme.fgMuted) }
            else if shown.isEmpty, error == nil {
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
        .confirmationDialog("Delete this session?", isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }),
                            titleVisibility: .visible, presenting: confirmDelete) { s in
            Button("Delete the session", role: .destructive) { Task { await run("session_delete", s) } }
        } message: { s in
            Text((s.live != nil ? "The session is still running: it is ended and its tmux pane closed. " : "")
                 + "“\(s.label)” and its transcript are removed from \(s.agent). This cannot be undone.")
        }
        .renameSession($renaming) { Task { await load() } }
        .navigationTitle("Sessions")
        .brandToolbar()
        .refreshable { await load() }
        .polling(every: 10) { await load() }
        .dateoScreen()
    }

    /// Running and working on a turn: the broker refuses to delete it.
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
        VStack(alignment: .leading, spacing: Theme.space(1) + 2) {
            HStack(spacing: Theme.space(2)) {
                AgentChip(agent: session.agent)
                StatusBadge(word: state.word, tone: state.tone, icon: state.icon, spinning: state.word == "Working")
                Spacer(minLength: 0)
                Text(Format.relative(seconds: session.lastActivity)).font(.captionText).foregroundStyle(Theme.fgSubtle)
            }
            Text(session.label).font(.tableMedium).foregroundStyle(Theme.fg).lineLimit(2)
            if let step { Text("Now: \(step)").font(.captionText).foregroundStyle(Theme.brand).lineLimit(2) }
            HStack(spacing: Theme.space(2)) {
                Text(Format.folder(session.cwd ?? "")).font(.dataSmall)
                if let b = session.gitBranch, !b.isEmpty {
                    HStack(spacing: 2) { IconView(.gitBranch, size: 12); Text(b).font(.dataSmall) }
                }
            }
            .foregroundStyle(Theme.fgSubtle).lineLimit(1)
            if let u = session.usage {
                Text("\(Format.tokens(Double((u.input ?? 0) + (u.cacheWrite ?? 0)))) in · \(Format.tokens(Double(u.output ?? 0))) out · \(Format.tokens(Double(u.cacheRead ?? 0))) cached")
                    .font(.captionText).foregroundStyle(Theme.fgSubtle).monospacedDigit()
            }
        }
        .padding(.vertical, Theme.space(1))
    }
}
