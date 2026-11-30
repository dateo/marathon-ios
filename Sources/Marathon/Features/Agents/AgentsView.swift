import SwiftUI

/// Every agent and every session in it, with what it does right now.
struct AgentsView: View {
    @Environment(AppModel.self) private var model
    @State private var agents: [AgentActivity] = []
    @State private var error: String?
    @State private var loaded = false
    @State private var terminal: TerminalTarget?

    var body: some View {
        List {
            if let error {
                Banner(tone: .danger, title: "Agents could not be loaded.", message: error)
                    .listRowBackground(Color.clear)
            }
            ForEach(agents) { agent in
                Section {
                    let sessions = agent.sessions ?? []
                    if sessions.isEmpty {
                        Text("No session running").font(.tableText).foregroundStyle(Theme.fgMuted)
                    }
                    ForEach(sessions) { s in
                        NavigationLink {
                            ChatView(agent: agent.agent, session: s.sessionId ?? "", title: s.label,
                                     canStop: agent.has("interrupt"), pane: s.pane)
                        } label: {
                            SessionActivityRow(session: s)
                        }
                        .disabled((s.sessionId ?? "").isEmpty)
                        .swipeActions(edge: .leading) {
                            if let p = s.pane, !p.isEmpty {
                                Button { terminal = TerminalTarget(agent: agent.agent, pane: p, title: s.label) } label: {
                                    Label("Terminal", lucide: .squareTerminal)
                                }
                                .tint(Theme.navBg)
                            }
                        }
                        .swipeActions {
                            if s.state == .working, agent.has("interrupt"), !(s.pane ?? "").isEmpty, let sid = s.sessionId {
                                Button(role: .destructive) { Task { await stop(agent.agent, sid) } } label: { Label("Stop", lucide: .square) }
                                    .tint(Theme.danger)
                            }
                        }
                    }
                    ForEach((agent.runs ?? []).prefix(5)) { RunRow(run: $0) }
                } header: {
                    HStack(spacing: Theme.space(2)) {
                        AgentChip(agent: agent.agent)
                        if agent.connected != true { StatusBadge(word: "Not connected", tone: .neutral, icon: .unplug) }
                        Spacer()
                        Text(agent.email).font(.captionText).foregroundStyle(Theme.fgSubtle).textCase(nil).lineLimit(1)
                        Button { terminal = TerminalTarget(agent: agent.agent, pane: nil, title: nil) } label: {
                            HStack(spacing: 4) { IconView(.squareTerminal, size: 16); Text("Terminal").font(.labelText).textCase(nil) }
                                .frame(minHeight: 32)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.brand)
                        .accessibilityLabel("Open the terminal of \(agent.agent)")
                    }
                }
                .dateoRow()
            }
        }
        .dateoList()
        .overlay {
            if loaded, agents.isEmpty, error == nil {
                EmptyState(icon: .bot, title: "No agents report yet",
                           message: "Agents appear here once their containers run and report to the stack.")
            } else if !loaded {
                IconView(.loaderCircle, size: 24, spinning: true).foregroundStyle(Theme.fgMuted)
            }
        }
        .navigationDestination(item: $terminal) { t in TerminalScreen(agent: t.agent, pane: t.pane, title: t.title) }
        .navigationTitle("Agents")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { NewSessionView() } label: { IconView(.plus, size: 20) }.accessibilityLabel("New session")
            }
        }
        .brandToolbar()
        .refreshable { await load() }
        .polling(every: 4) { await load() }
        .dateoScreen()
    }

    private func load() async {
        guard let client = model.client else { return }
        do {
            agents = try await client.get("/api/activity", as: ActivityResponse.self).agents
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
}

struct SessionActivityRow: View {
    var session: SessionActivity

    var body: some View {
        let b = session.badge
        VStack(alignment: .leading, spacing: Theme.space(1) + 2) {
            HStack(spacing: Theme.space(2)) {
                StatusBadge(word: b.word, tone: b.tone, icon: b.icon, spinning: session.state == .working)
                Spacer(minLength: 0)
                Text(Format.relative(seconds: session.since)).font(.captionText).foregroundStyle(Theme.fgSubtle)
            }
            Text(session.label).font(.tableMedium).foregroundStyle(Theme.fg).lineLimit(2)
            if session.state == .working, let tool = session.tool?.name, !tool.isEmpty {
                Text([tool, session.tool?.detail ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.dataSmall).foregroundStyle(Theme.fgMuted).lineLimit(2)
            } else if let t = session.text, !t.isEmpty {
                Text(t).font(.captionText).foregroundStyle(Theme.fgMuted).lineLimit(2)
            }
            HStack(spacing: Theme.space(2)) {
                Text(Format.folder(session.cwd ?? "")).font(.dataSmall).foregroundStyle(Theme.fgSubtle)
                if let m = session.model, !m.isEmpty { Text(m).font(.captionText).foregroundStyle(Theme.fgSubtle) }
            }
            .lineLimit(1)
        }
        .padding(.vertical, Theme.space(1))
    }
}

struct RunRow: View {
    var run: Run
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.space(1)) {
            HStack(spacing: Theme.space(2)) {
                StatusBadge(word: word, tone: tone, icon: icon, spinning: run.status == "active")
                Text(run.title).font(.tableText).foregroundStyle(Theme.fg).lineLimit(1)
                Spacer(minLength: 0)
                if let s = run.step, !s.isEmpty { Text(s).font(.dataSmall).foregroundStyle(Theme.fgSubtle) }
            }
            if run.status == "active", let p = run.percent, p > 0 {
                ProgressView(value: p, total: 100).tint(Theme.brand)
            }
            if let m = run.message, !m.isEmpty { Text(m).font(.captionText).foregroundStyle(Theme.fgMuted).lineLimit(2) }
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

/// Starts another session on an agent (`/api/new-session`, an A2UI form).
struct NewSessionView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var surface: A2UISurface?
    @State private var error: String?

    var body: some View {
        Group {
            if let surface {
                A2UISurfaceView(surface: surface) { button, context in
                    try await model.client?.action(name: button.event, surfaceId: surface.surfaceId,
                                                   sourceComponentId: button.id, context: context)
                    dismiss()
                }
            } else if let error {
                EmptyState(icon: .triangleAlert, title: "No new session possible", message: error)
            } else {
                IconView(.loaderCircle, size: 24, spinning: true).foregroundStyle(Theme.fgMuted)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bgPage)
        .navigationTitle("New session")
        .navigationBarTitleDisplayMode(.inline)
        .dateoScreen()
        .task {
            do {
                let r = try await model.client?.get("/api/new-session", as: JSONValue.self)
                surface = A2UISurface(messages: r?["a2ui"]?.array ?? [])
                if surface == nil { error = "The stack sent no form to start a session with. Update the stack, then try again." }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

/// Which tmux to open: the agent's, or one session's pane in it.
struct TerminalTarget: Hashable, Identifiable {
    var agent: String
    var pane: String?
    var title: String?
    var id: String { agent + (pane ?? "") }
}
