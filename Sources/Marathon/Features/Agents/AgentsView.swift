import SwiftUI

/// Every agent and every Claude session in it, with what it does right now.
struct AgentsView: View {
    @Environment(AppModel.self) private var model
    @State private var agents: [AgentActivity] = []
    @State private var error: String?
    @State private var loaded = false

    var body: some View {
        List {
            if let error { Section { Text(error).foregroundStyle(.red).font(.callout) } }
            ForEach(agents) { agent in
                Section {
                    let sessions = agent.sessions ?? []
                    if sessions.isEmpty {
                        Text("No Claude session running").foregroundStyle(.secondary)
                    }
                    ForEach(sessions) { s in
                        NavigationLink {
                            ChatView(agent: agent.agent, session: s.sessionId ?? "", title: s.label,
                                     canStop: agent.has("interrupt"))
                        } label: {
                            SessionActivityRow(session: s)
                        }
                        .disabled((s.sessionId ?? "").isEmpty)
                        .swipeActions {
                            if s.state == .working, agent.has("interrupt"), !(s.pane ?? "").isEmpty, let sid = s.sessionId {
                                Button("Stop", role: .destructive) { Task { await stop(agent.agent, sid) } }
                            }
                        }
                    }
                    ForEach((agent.runs ?? []).prefix(5)) { RunRow(run: $0) }
                } header: {
                    HStack {
                        Circle().fill(agent.connected == true ? Color.green : Color.gray).frame(width: 8, height: 8)
                        Text(agent.agent)
                        Spacer()
                        Text(agent.email).textCase(nil).font(.caption)
                    }
                }
            }
        }
        .overlay {
            if loaded, agents.isEmpty, error == nil { Notice(title: "No agents", message: "No agent has reported to the broker yet.", symbol: "person.3") }
            else if !loaded { ProgressView() }
        }
        .navigationTitle("Agents")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { NewSessionView() } label: { Image(systemName: "plus") }.accessibilityLabel("New session")
            }
        }
        .refreshable { await load() }
        .polling(every: 4) { await load() }
    }

    private func load() async {
        guard let client = model.client else { return }
        do {
            agents = try await client.get("/api/activity", as: ActivityResponse.self).agents
            error = nil
        } catch {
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

struct SessionActivityRow: View {
    var session: SessionActivity

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                StateBadge(state: session.state)
                Text(session.label).font(.subheadline.weight(.medium)).lineLimit(1)
            }
            if session.state == .working, let tool = session.tool?.name, !tool.isEmpty {
                Text([tool, session.tool?.detail ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(2)
            } else if let t = session.text, !t.isEmpty {
                Text(t).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            HStack(spacing: 8) {
                Text(Format.folder(session.cwd ?? "")).font(.caption2).foregroundStyle(.secondary)
                if let m = session.model, !m.isEmpty { Text(m).font(.caption2).foregroundStyle(.secondary) }
                Spacer()
                Text(Format.relative(seconds: session.since)).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

struct StateBadge: View {
    var state: SessionActivity.State
    var body: some View {
        switch state {
        case .waiting: Badge(text: "Waiting for you", color: .orange, symbol: "hand.raised")
        case .working: Badge(text: "Working", color: .blue, symbol: "gearshape.2")
        case .background: Badge(text: "Background", color: .teal, symbol: "hourglass")
        case .new: Badge(text: "New", color: .purple)
        case .idle: Badge(text: "Idle", color: .green)
        case .sleeping: Badge(text: "Sleeping", color: .gray, symbol: "moon.zzz")
        }
    }
}

struct RunRow: View {
    var run: Run
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: icon).foregroundStyle(color)
                Text(run.title).font(.subheadline).lineLimit(1)
                Spacer()
                if let s = run.step, !s.isEmpty { Text(s).font(.caption).foregroundStyle(.secondary) }
            }
            if run.status == "active", let p = run.percent, p > 0 { ProgressView(value: p, total: 100) }
            if let m = run.message, !m.isEmpty { Text(m).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
        }
    }
    private var icon: String {
        switch run.status {
        case "active": return "arrow.triangle.2.circlepath"
        case "success": return "checkmark.circle.fill"
        case "failure": return "xmark.octagon.fill"
        default: return "minus.circle"
        }
    }
    private var color: Color {
        switch run.status {
        case "active": return .blue
        case "success": return .green
        case "failure": return .red
        default: return .gray
        }
    }
}

/// Starts another Claude session on an agent (`/api/new-session`, an A2UI form).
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
                Notice(title: "Cannot start a session", message: error)
            } else {
                ProgressView()
            }
        }
        .navigationTitle("New session")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do {
                let r = try await model.client?.get("/api/new-session", as: JSONValue.self)
                surface = A2UISurface(messages: r?["a2ui"]?.array ?? [])
                if surface == nil { error = "The broker sent no form." }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
