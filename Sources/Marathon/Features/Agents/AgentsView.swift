import SwiftUI

/// Every agent and every session in it, with what it does right now: the
/// session's face and a line in plain words, what the agent needs (signing in,
/// sessions a restart stopped), and the way to the terminal.
struct AgentsView: View {
    @Environment(AppModel.self) private var model
    @State private var agents: [AgentActivity] = []
    @State private var error: String?
    @State private var loaded = false
    @State private var terminal: TerminalTarget?
    @State private var request: RequestTarget?
    @State private var newSessionAgent: NewSessionTarget?
    @State private var busy: Set<String> = []
    @State private var rowErrors: [String: String] = [:]
    @State private var editingLook: AgentLookTarget?
    @State private var chat: ChatTarget?
    @State private var confirmStop: StopTarget?
    @State private var confirmForget: ForgetTarget?

    var body: some View {
        List {
            if let error, !agents.isEmpty {
                Banner.error("The agents could not be updated.", error) { await load() }
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            if !agents.isEmpty {
                Text(summary).dateoText(.caption).foregroundStyle(Theme.fgMuted)
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            ForEach(agents) { agent in
                Section {
                    agentFacts(agent)
                    restarted(agent)
                    let sessions = agent.sessions ?? []
                    if sessions.isEmpty {
                        Text("No session running").dateoText(.table).foregroundStyle(Theme.fgMuted)
                    }
                    ForEach(sessions) { s in sessionRow(agent, s) }
                    ForEach((agent.runs ?? []).prefix(5)) { RunRow(run: $0) }
                } header: {
                    header(agent)
                }
                .dateoRow()
            }
        }
        .dateoList()
        .overlay {
            if agents.isEmpty, let error {
                EmptyState(errorTitle: "The agents could not be loaded", error: error) { await load() }
            } else if loaded, agents.isEmpty {
                EmptyState(icon: .bot, title: "No agents report yet",
                           message: "Agents appear here once their containers run and report to the stack.")
            } else if !loaded {
                LoadingSkeleton()
            }
        }
        .navigationDestination(item: $terminal) { t in TerminalScreen(agent: t.agent, pane: t.pane, title: t.title, mode: t.mode) }
        .navigationDestination(item: $request) { r in InboxItemView(itemId: r.id) }
        .navigationDestination(item: $newSessionAgent) { t in NewSessionView(agent: t.agent) }
        .navigationDestination(item: $chat) { c in
            ChatView(agent: c.agent, session: c.session, title: c.title, canStop: c.canStop, pane: c.pane)
        }
        .sheet(item: $editingLook) { t in AgentLookView(agent: t.agent) }
        .confirmationDialog(confirmStop.map { "Stop session \u{201C}\($0.label)\u{201D}?" } ?? "",
                            isPresented: Binding(get: { confirmStop != nil }, set: { if !$0 { confirmStop = nil } }),
                            titleVisibility: .visible, presenting: confirmStop) { t in
            Button("Stop session", role: .destructive) { Task { await stop(t.agent, t.session) } }
        } message: { _ in
            Text("The agent stops its current turn. The conversation stays, and you can continue it with a new prompt.")
        }
        .confirmationDialog(confirmForget.map { "Forget session \u{201C}\($0.session.label)\u{201D}?" } ?? "",
                            isPresented: Binding(get: { confirmForget != nil }, set: { if !$0 { confirmForget = nil } }),
                            titleVisibility: .visible, presenting: confirmForget) { t in
            Button("Forget session", role: .destructive) { Task { await restartAction("dismiss", t.agent, t.session) } }
        } message: { _ in
            Text("It leaves this list and can no longer be resumed from here. Its transcript stays.")
        }
        .navigationTitle("Agents")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { NewSessionView() } label: { IconButtonLabel(icon: .plus) }.accessibilityLabel("New session")
            }.noGlass()
        }
        .brandToolbar()
        .refreshable { await load() }
        .polling(every: 4) { await load() }
        .dateoScreen()
    }

    /// "3 sessions working · 1 waiting for you · 2 idle".
    private var summary: String {
        let all = agents.flatMap { $0.sessions ?? [] }
        let working = all.filter { [.working, .background].contains($0.state) }.count
        let waiting = all.filter { $0.state == .waiting }.count
        let idle = all.count - working - waiting
        let sessions = working == 1 ? "1 session" : "\(working) sessions"
        return "\(sessions) working · \(waiting) waiting for you · \(idle) idle"
    }

    // MARK: Agent

    private func header(_ agent: AgentActivity) -> some View {
        HStack(spacing: Dateo.space2) {
            AgentChip(agent: agent.agent)
            if agent.connected != true { StatusBadge(word: "No reports", tone: .neutral, icon: .unplug) }
            Spacer()
            Text(agent.email).dateoText(.caption).foregroundStyle(Theme.fgSubtle).textCase(nil).lineLimit(1)
            Menu {
                // A local-model agent has only its conversation: no terminal.
                if !agent.isLocal {
                    Button { terminal = TerminalTarget(agent: agent.agent) } label: { Label("Open the agent's terminal", lucide: .squareTerminal) }
                }
                Button { newSessionAgent = NewSessionTarget(agent: agent.agent) } label: { Label("New session", lucide: .plus) }
                if let ports = model.ports[agent.agent], !ports.isEmpty, let base = model.config?.baseURL {
                    Menu {
                        ForEach(ports, id: \.port) { p in
                            if let url = AgentLinks.url(base: base, hostPort: p.host) {
                                Link(destination: url) { Label("Port \(p.port)", lucide: .externalLink) }
                            }
                        }
                    } label: { Label("Open a port", lucide: .globe) }
                }
                if model.isAdmin {
                    Button { editingLook = AgentLookTarget(agent: agent.agent) } label: { Label("Name and icon", lucide: .pencil) }
                }
                if agent.needsLogin {
                    Button { terminal = TerminalTarget(agent: agent.agent, title: "Sign in", mode: "login") } label: { Label("Sign in", lucide: .logIn) }
                }
            } label: {
                IconButtonLabel(icon: .ellipsis)
            }
            .foregroundStyle(Theme.fgMuted)
            .accessibilityLabel("Actions for \(model.agentName(agent.agent))")
        }
        .padding(.top, -Dateo.space2)
        .padding(.bottom, -Dateo.space2)
        .dateoHeader()
    }

    @ViewBuilder private func agentFacts(_ agent: AgentActivity) -> some View {
        if agent.isLocal {
            HStack {
                StatusBadge(word: "Local model: \((agent.model ?? "").isEmpty ? "unknown" : agent.model!)", tone: .info)
                Spacer(minLength: 0)
            }
        }
        if agent.needsLogin {
            HStack(spacing: Dateo.space2) {
                StatusBadge(word: "Not signed in", tone: .warning)
                Spacer(minLength: 0)
                Button { terminal = TerminalTarget(agent: agent.agent, title: "Sign in", mode: "login") } label: {
                    ButtonLabel("Sign in", icon: .logIn)
                }
                .buttonStyle(DateoButtonStyle(role: .primary, fullWidth: false))
            }
        }
    }

    /// Sessions a container restart stopped: resume them where they were, or forget them.
    @ViewBuilder private func restarted(_ agent: AgentActivity) -> some View {
        let stopped = agent.restarted ?? []
        if !stopped.isEmpty {
            VStack(alignment: .leading, spacing: Dateo.space2) {
                HStack {
                    Text("Stopped by restart").dateoText(.label).foregroundStyle(Theme.warning)
                    Spacer()
                    if stopped.count > 1 {
                        Button {
                            Task { for r in stopped { await restartAction("resume", agent.agent, r) } }
                        } label: { ButtonLabel("Resume all", icon: .rotateCcw) }
                        .buttonStyle(DateoButtonStyle(role: .standard, fullWidth: false))
                    }
                }
                ForEach(stopped) { r in
                    VStack(alignment: .leading, spacing: Dateo.space1) {
                        HStack(spacing: Dateo.space2) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(r.label).dateoText(.table).foregroundStyle(Theme.fg).lineLimit(2)
                                Text(Format.folder(r.cwd ?? "")).dateoText(.data).foregroundStyle(Theme.fgSubtle)
                            }
                            Spacer(minLength: 0)
                            Button { Task { await restartAction("resume", agent.agent, r) } } label: {
                                ButtonLabel("Resume", icon: .rotateCcw, busy: busy.contains(r.sessionId))
                            }
                            .buttonStyle(DateoButtonStyle(role: .primary, fullWidth: false))
                            .disabled(busy.contains(r.sessionId))
                            .accessibilityLabel("Resume \(r.label)")
                            Button { confirmForget = ForgetTarget(agent: agent.agent, session: r) } label: {
                                IconButtonLabel(icon: .x, size: 16)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(Theme.fgMuted)
                            .accessibilityLabel("Forget \(r.label)")
                        }
                        if let e = rowErrors[r.sessionId] { Text(e).dateoText(.caption).foregroundStyle(Theme.danger) }
                    }
                }
            }
            .padding(Dateo.space3)
            .background(Theme.warningSoft, in: RoundedRectangle(cornerRadius: Theme.radiusMd))
            .listRowInsets(EdgeInsets(top: Dateo.space2, leading: Dateo.space3, bottom: Dateo.space2, trailing: Dateo.space3))
        }
    }

    // MARK: Session

    private func sessionRow(_ agent: AgentActivity, _ s: SessionActivity) -> some View {
        let openable = !((s.sessionId ?? "").isEmpty && (s.pane ?? "").isEmpty)
        return HStack(alignment: .top, spacing: 0) {
            Button {
                chat = ChatTarget(agent: agent.agent, session: s.sessionId ?? "", title: s.label,
                                  canStop: agent.has("interrupt"), pane: s.pane)
            } label: {
                SessionActivityRow(agent: agent.agent, session: s).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!openable)
            // The row's actions, always visible (swipe and long-press are shortcuts to the same).
            RowMenu(label: "Actions for \(s.label)") { sessionActions(agent, s) }
        }
        .swipeActions(edge: .leading) {
            if let item = s.waitingItem, !item.isEmpty {
                Button { request = RequestTarget(id: item) } label: { Label(answerWord(s), lucide: .hand) }
                    .tint(Theme.warning)
            }
            if let p = s.pane, !p.isEmpty, !agent.isLocal {
                Button { terminal = TerminalTarget(agent: agent.agent, pane: p, title: s.label) } label: {
                    Label("Terminal", lucide: .squareTerminal)
                }
                .tint(Theme.brand)
            }
        }
        .swipeActions {
            if canStop(agent, s), let sid = s.sessionId {
                Button { confirmStop = StopTarget(agent: agent.agent, session: sid, label: s.label) } label: { Label("Stop", lucide: .square) }
                    .tint(Theme.danger)
            }
        }
        .contextMenu { sessionActions(agent, s) }
    }

    private func canStop(_ agent: AgentActivity, _ s: SessionActivity) -> Bool {
        s.state == .working && agent.has("interrupt") && !(s.pane ?? "").isEmpty && s.sessionId != nil
    }

    @ViewBuilder private func sessionActions(_ agent: AgentActivity, _ s: SessionActivity) -> some View {
        if let item = s.waitingItem, !item.isEmpty {
            Button { request = RequestTarget(id: item) } label: { Label(answerWord(s), lucide: .hand) }
        }
        if let p = s.pane, !p.isEmpty, !agent.isLocal {
            Button { terminal = TerminalTarget(agent: agent.agent, pane: p, title: s.label) } label: {
                Label("Open in the terminal", lucide: .squareTerminal)
            }
        }
        if canStop(agent, s), let sid = s.sessionId {
            Button(role: .destructive) { confirmStop = StopTarget(agent: agent.agent, session: sid, label: s.label) } label: {
                Label("Stop session", lucide: .square)
            }
        }
    }

    /// "Continue" for an interrupted session, "Answer" when it waits, "Reply" to a finished turn.
    private func answerWord(_ s: SessionActivity) -> String {
        if s.waiting == "interrupted" { return "Continue" }
        if s.state == .waiting { return "Answer" }
        return "Reply"
    }

    // MARK: Data

    private func load() async {
        guard let client = model.client else { return }
        do {
            agents = try await client.get("/api/activity", as: ActivityResponse.self).agents
            model.noteAgents(agents)
            error = nil
        } catch {
            if (error as? BrokerError)?.isUnauthorized == true { model.sessionEnded(); return }
            self.error = error.localizedDescription
        }
        loaded = true
    }

    private func stop(_ agent: String, _ session: String) async {
        do {
            try await model.client?.post("/api/chat/interrupt", ["agent": agent, "session": session])
            Haptics.success()
            await load()
        } catch {
            self.error = error.localizedDescription
            Haptics.error()
        }
    }

    /// `POST /api/restarted/resume` or `/dismiss`.
    private func restartAction(_ action: String, _ agent: String, _ r: RestartedSession) async {
        busy.insert(r.sessionId)
        rowErrors[r.sessionId] = nil
        defer { busy.remove(r.sessionId) }
        do {
            try await model.client?.post("/api/restarted/\(action)", ["agent": agent, "session": r.sessionId])
            Haptics.success()
            await load()
        } catch {
            rowErrors[r.sessionId] = error.localizedDescription
            Haptics.error()
        }
    }
}

struct RequestTarget: Hashable, Identifiable { var id: String }
struct ChatTarget: Hashable, Identifiable {
    var agent: String
    var session: String
    var title: String
    var canStop = false
    var pane: String? = nil
    var id: String { agent + "/" + session + (pane ?? "") }
}
private struct StopTarget: Hashable, Identifiable {
    var agent: String
    var session: String
    var label: String
    var id: String { agent + "/" + session }
}
private struct ForgetTarget: Identifiable {
    var agent: String
    var session: RestartedSession
    var id: String { agent + "/" + session.sessionId }
}
struct NewSessionTarget: Hashable, Identifiable {
    var agent: String
    var id: String { agent }
}

extension SessionActivity {
    /// The session's state as a StatusBadge (the same words as the web UI).
    var badge: KindBadge {
        switch state {
        case .waiting:
            if waiting == "interrupted" { return KindBadge(word: "Interrupted", tone: .danger, icon: .unplug) }
            if waiting == "idle", let n = waitingOpen, n > 0 {
                return KindBadge(word: n == 1 ? "1 open point" : "\(n) open points", tone: .warning, icon: .listChecks)
            }
            return KindBadge(word: "Needs you", tone: .warning, icon: .hand)
        case .working: return KindBadge(word: "Working", tone: .info, icon: .loaderCircle)
        case .background: return KindBadge(word: "Background", tone: .info, icon: .hourglass)
        case .new: return KindBadge(word: "New", tone: .info)
        case .idle: return KindBadge(word: "Idle", tone: .success)
        case .sleeping: return KindBadge(word: "Sleeping", tone: .neutral, icon: .moon)
        }
    }

    /// What the session does, in plain words, as the web UI's speech bubble says it.
    var bubble: (main: String, sub: String?) {
        let toolLine = [tool?.name ?? "", tool?.detail ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        switch state {
        case .waiting:
            switch waiting {
            case "interrupted":
                return ("Interrupted: a background command was stopped", "The session restarted mid-task and does not continue by itself.")
            case "dialog": return ("Asks before it starts", nil)
            case "question", "ask": return ("Has a question for you", toolLine.isEmpty ? nil : toolLine)
            case "permission": return ("Waits for your decision", toolLine.isEmpty ? nil : toolLine)
            case "idle":
                if let n = waitingOpen, n > 0 {
                    return (n == 1 ? "Finished, 1 open point for you" : "Finished, \(n) open points for you", nil)
                }
                return ("Waits for you in the terminal", waitingFor)
            default:
                return ("Waits for you in the terminal", waitingFor)
            }
        case .working:
            return (toolLine.isEmpty ? "Thinking" : toolLine, nil)
        case .background:
            let n = shells ?? 1
            return (n == 1 ? "Waiting for a background shell" : "Waiting for \(n) background shells", "Continues by itself when they finish.")
        case .new:
            return ("New session, no prompt yet", nil)
        case .idle, .sleeping:
            if waiting == "idle" { return ("Finished, waiting for your next prompt", text) }
            let idleFor = Format.relative(seconds: self.since).replacingOccurrences(of: "\u{00A0}", with: " ").lowercased()
                .replacingOccurrences(of: " ago", with: "")
            return ("Idle for \(idleFor)", text)
        }
    }
}

struct SessionActivityRow: View {
    var agent: String
    var session: SessionActivity

    var body: some View {
        let b = session.badge
        let bubble = session.bubble
        HStack(alignment: .top, spacing: Dateo.space3) {
            AgentFace(agent: agent, mood: AgentMood(session), size: Dateo.space10)
            VStack(alignment: .leading, spacing: Dateo.space1) {
                HStack(spacing: Dateo.space2) {
                    StatusBadge(word: b.word, tone: b.tone, icon: b.icon, spinning: session.state == .working)
                    Spacer(minLength: 0)
                    Text(Format.relative(seconds: session.since)).dateoText(.caption).foregroundStyle(Theme.fgSubtle)
                }
                Text(session.label).dateoText(.label).foregroundStyle(Theme.fg).lineLimit(2)
                if let step = session.currentStep {
                    Text(step).dateoText(.caption, weight: 500).foregroundStyle(Theme.fg).lineLimit(2)
                }
                Text(MarkdownText.preview(bubble.main))
                    .dateoText(.caption)
                    .foregroundStyle(Theme.fgMuted).lineLimit(2)
                if let sub = bubble.sub, !sub.isEmpty {
                    Text(MarkdownText.preview(sub)).dateoText(.caption).foregroundStyle(Theme.fgSubtle).lineLimit(2)
                }
                HStack(spacing: Dateo.space2) {
                    Text(Format.folder(session.cwd ?? "")).dateoText(.data).foregroundStyle(Theme.fgSubtle)
                    if let m = session.model, !m.isEmpty {
                        Text(m).dateoText(.caption).foregroundStyle(Theme.fgSubtle)
                    }
                    if let c = session.context, c > 0 {
                        Text("Context \(Format.tokens(Double(c)))").dateoText(.caption).foregroundStyle(Theme.fgSubtle)
                    }
                }
                .lineLimit(1)
            }
        }
        .padding(.vertical, Dateo.space1)
    }
}

struct RunRow: View {
    var run: Run
    var body: some View {
        VStack(alignment: .leading, spacing: Dateo.space1) {
            HStack(spacing: Dateo.space2) {
                StatusBadge(word: word, tone: tone, icon: icon, spinning: run.status == "active")
                Text(run.title).dateoText(.table).foregroundStyle(Theme.fg).lineLimit(1)
                Spacer(minLength: 0)
                if let s = run.step, !s.isEmpty { Text(s).dateoText(.caption).foregroundStyle(Theme.fgSubtle) }
            }
            if run.status == "active", let p = run.percent, p > 0 {
                ProgressView(value: p, total: 100).tint(Theme.brand)
            }
            if let m = run.message, !m.isEmpty { Text(MarkdownText.preview(m)).dateoText(.caption).foregroundStyle(Theme.fgMuted).lineLimit(2) }
        }
    }
    private var word: String {
        switch run.status {
        case "active": return "Running"
        case "success": return "Done"
        case "failure": return "Did not finish"
        case "cancelled": return "Cancelled"
        default: return "Abandoned"
        }
    }
    private var icon: Lucide? {
        switch run.status {
        case "active": return .loaderCircle
        case "success": return .circleCheck
        case "failure": return .circleX
        default: return nil
        }
    }
    private var tone: Tone {
        switch run.status {
        case "active": return .info
        case "success": return .success
        case "failure": return .danger
        default: return .neutral
        }
    }
}

/// Starts another session on an agent (`/api/new-session`, an A2UI form). The
/// form depends on the agent (its earlier sessions to continue, its teams), so
/// it reloads when another agent is picked. A started session opens in the
/// terminal, as on the web.
struct NewSessionView: View {
    @Environment(AppModel.self) private var model
    var agent: String? = nil

    @State private var surface: A2UISurface?
    @State private var error: String?
    @State private var started: TerminalTarget?
    /// A local-model agent's new session: it has no terminal to open.
    @State private var startedLocal: String?

    var body: some View {
        Group {
            if let a = startedLocal {
                EmptyState(icon: .circleCheck, title: "Session started",
                           message: "\(model.agentName(a)) runs on the stack's own model and has no terminal. Its session shows on the Agents tab in a moment; open its conversation there.")
            } else if let surface {
                A2UISurfaceView(surface: surface) { button, context in
                    let r = try await model.client?.action(name: button.event, surfaceId: surface.surfaceId,
                                                           sourceComponentId: button.id, context: context)
                    let a = r?["agent"]?.string ?? context["agent"]?.strings.first ?? agent ?? ""
                    if !a.isEmpty, model.isLocal(a) {
                        startedLocal = a
                    } else if !a.isEmpty {
                        let pane = r?["pane"]?.string
                        started = TerminalTarget(agent: a, pane: (pane?.isEmpty == false) ? pane : nil, title: "Started on \(a)")
                    }
                }
                .id(surface.surfaceId + (surface.data["agent"]?.strings.first ?? ""))
            } else if let error {
                EmptyState(errorTitle: "No new session possible", error: error) { self.error = nil; await load(agent: agent, keep: nil) }
            } else {
                IconView(.loaderCircle, size: 24, spinning: true, delayed: true).foregroundStyle(Theme.fgMuted)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bgPage)
        .navigationTitle("New session")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $started) { t in TerminalScreen(agent: t.agent, pane: t.pane, title: t.title) }
        .dateoScreen()
        .task { await load(agent: agent, keep: nil) }
    }

    /// Loads the form for an agent; `keep` carries the folder and prompt already typed.
    private func load(agent: String?, keep: JSONValue?) async {
        do {
            let q = agent.map { ["agent": $0] } ?? [:]
            let r = try await model.client?.get("/api/new-session", query: q, as: JSONValue.self)
            guard let s = A2UISurface(messages: r?["a2ui"]?.array ?? []) else {
                error = "The stack sent no form to start a session with. Update the stack, then try again."
                return
            }
            if let keep {
                for key in ["folder", "prompt", "addDirsText"] {
                    if let v = keep[key]?.string, !v.isEmpty { s.setText(v, at: "/\(key)") }
                }
            }
            let chosen = s.data["agent"]?.strings.first
            s.onChange = { [weak s] path in
                guard path == "/agent", let s, let picked = s.data["agent"]?.strings.first, picked != chosen else { return }
                let typed = s.data
                Task { await load(agent: picked, keep: typed) }
            }
            surface = s
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Which terminal to open: the agent's whole tmux, one session's pane in it,
/// or (`mode` "login") the agent's account sign-in.
struct TerminalTarget: Hashable, Identifiable {
    var agent: String
    var pane: String? = nil
    var title: String? = nil
    var mode: String? = nil
    var id: String { agent + (pane ?? "") + (mode ?? "") }
}
