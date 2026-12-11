import SwiftUI

// Teams (phei, through the broker's /api/phei/teams): agents that work together
// through phei. They see each other, hand tasks on and ask the leader first. A
// standing team is made from agents here and can be edited; a team a leader
// formed can be given agents (phei then makes it standing). Any team can be
// deleted, also one its agents formed and left behind.

struct TeamView: Decodable, Identifiable, Hashable, Sendable {
    struct Team: Decodable, Hashable, Sendable {
        struct Spawn: Codable, Hashable, Sendable { var mode: String; var max: Int }
        struct Member: Decodable, Hashable, Sendable { var sessionId: String; var agent: String; var role: String }
        var id: String
        var name: String
        var agents: [String]?
        var leaderAgent: String?
        var spawn: Spawn?
        var members: [Member]?
    }
    struct Peer: Decodable, Hashable, Sendable {
        struct Info: Decodable, Hashable, Sendable { var state: String? }
        struct RunInfo: Decodable, Hashable, Sendable { var title: String? }
        var sessionId: String
        var agent: String?
        var role: String?
        var label: String?
        var info: Info?
        var run: RunInfo?
    }
    struct TeamTask: Decodable, Hashable, Sendable {
        var id: String
        var title: String?
        var status: String?
        var spawnAgent: String?
        var assignee: String?
    }

    var team: Team
    var peers: [Peer]?
    var tasks: [TeamTask]?

    var id: String { team.id }
    var standing: Bool { !(team.agents ?? []).isEmpty }
    /// A team a lead session formed itself: it has no agents yet, but can be given some.
    var led: Bool { !standing && (team.members ?? []).contains { $0.role == "leader" } }
    var openTasks: Int { (tasks ?? []).filter { $0.status == "open" || $0.status == "assigned" }.count }

    /// The task the leader started this member's session for.
    func spawnedTask(_ sessionId: String) -> TeamTask? {
        (tasks ?? []).first { $0.spawnAgent != nil && $0.assignee == sessionId && $0.status == "assigned" }
    }
}

struct TeamsView: View {
    @Environment(AppModel.self) private var model
    @State private var teams: [TeamView] = []
    @State private var agents: [AgentActivity] = []
    @State private var error: String?
    @State private var loaded = false
    @State private var editing: TeamForm.Target?
    @State private var deleting: TeamView?

    var body: some View {
        List {
            Section {
                Text("Agents that work together through phei: they see each other, hand tasks on, and ask the leader first.")
                    .dateoText(.caption).foregroundStyle(Theme.fgMuted)
            }
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
            if let error {
                Banner.error("Teams could not be loaded.", error) { await load() }.listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            ForEach(teams) { t in
                TeamCard(view: t, agents: agents,
                         edit: { editing = .edit(t) },
                         delete: { deleting = t },
                         changed: { Task { await load() } })
                    .dateoRow()
            }
        }
        .dateoList()
        .overlay {
            if !loaded, let error {
                EmptyState(errorTitle: "Teams could not be loaded", error: error) { await load() }
            } else if loaded, teams.isEmpty, error == nil {
                EmptyState(icon: .users, title: "No teams", message: "Make one from your agents with New team.") {
                    Button { editing = .new } label: { ButtonLabel("New team", icon: .plus) }
                        .buttonStyle(DateoButtonStyle(role: .primary, fullWidth: false))
                }
            } else if !loaded {
                LoadingSkeleton()
            }
        }
        .navigationTitle("Teams")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { editing = .new } label: { IconButtonLabel(icon: .plus) }.accessibilityLabel("New team")
            }.noGlass()
        }
        .sheet(item: $editing) { target in
            TeamForm(target: target, agents: agents.map(\.agent)) { Task { await load() } }
        }
        .confirmationDialog("Delete team \u{201C}\(deleting?.team.name ?? "")\u{201D}?",
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { t in
            Button("Delete team", role: .destructive) { Task { await delete(t) } }
        } message: { _ in
            Text("Its sessions leave the team and are told; its open tasks are dropped. The agents keep working on their own.")
        }
        .refreshable { await load() }
        .polling(every: 10) { await load() }
        .dateoScreen()
    }

    private func load() async {
        guard let client = model.client else { return }
        do {
            let v = try await client.get("/api/phei/teams", as: JSONValue.self)
            let data = try JSONEncoder().encode(v.array ?? [])
            teams = (try? BrokerClient.decoder.decode([TeamView].self, from: data)) ?? []
            if let a = try? await client.get("/api/activity", as: ActivityResponse.self) { agents = a.agents }
            error = nil
        } catch {
            if (error as? BrokerError)?.isUnauthorized == true { model.sessionEnded(); return }
            self.error = error.localizedDescription
        }
        loaded = true
    }

    private func delete(_ t: TeamView) async {
        do {
            _ = try await model.client?.data("DELETE", "/api/phei/teams/\(t.team.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? t.team.id)")
            Haptics.success()
        } catch {
            self.error = error.localizedDescription
            Haptics.error()
        }
        await load()
    }
}

private struct TeamCard: View {
    @Environment(AppModel.self) private var model
    var view: TeamView
    var agents: [AgentActivity]
    var edit: () -> Void
    var delete: () -> Void
    var changed: () -> Void
    @State private var error: String?
    @State private var confirmLeave: TeamView.Team.Member?

    private var teamPath: String {
        "/api/phei/teams/\(view.team.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? view.team.id)"
    }

    /// Running sessions of the team's agents that are not members yet.
    private var addable: [(agent: String, session: SessionActivity)] {
        guard view.standing else { return [] }
        let members = Set((view.team.members ?? []).map(\.sessionId))
        return agents.filter { (view.team.agents ?? []).contains($0.agent) }.flatMap { a in
            (a.sessions ?? []).compactMap { s -> (agent: String, session: SessionActivity)? in
                guard let id = s.sessionId, !id.isEmpty, !members.contains("cc-\(id)") else { return nil }
                return (agent: a.agent, session: s)
            }
        }
    }

    var body: some View {
        let t = view.team
        let members = t.members ?? []
        let acting = members.first { $0.role == "leader" }
        VStack(alignment: .leading, spacing: Dateo.space2) {
            HStack(spacing: Dateo.space2) {
                Text(t.name).panelTitle()
                StatusBadge(word: view.standing ? "Standing" : "Formed by its agents", tone: view.standing ? .info : .neutral)
                Spacer(minLength: 0)
                Menu {
                    if view.standing {
                        Button { edit() } label: { Label("Edit", lucide: .pencil) }
                    } else if view.led {
                        Button { edit() } label: { Label("Add agents", lucide: .pencil) }
                    }
                    if !addable.isEmpty {
                        Menu {
                            ForEach(addable, id: \.session.id) { a in
                                Button("\(a.agent) · \(a.session.label)") { Task { await add(a.session) } }
                            }
                            } label: { Label("Add a session", lucide: .userPlus) }
                    }
                    Button(role: .destructive) { delete() } label: { Label("Delete", lucide: .trash2) }
                } label: {
                    IconButtonLabel(icon: .ellipsis)
                }
                .foregroundStyle(Theme.fgMuted)
                .accessibilityLabel("Actions for team \(t.name)")
            }
            if view.standing {
                FlowLayout(spacing: Dateo.space2) {
                    Text("Agents:").dateoText(.caption).foregroundStyle(Theme.fgMuted)
                    ForEach(t.agents ?? [], id: \.self) { AgentChip(agent: $0) }
                }
            }
            Text(leaderLine(t, acting: acting)).dateoText(.caption).foregroundStyle(Theme.fgMuted)
            if let s = t.spawn {
                Text("The leader starts sessions: \(s.mode == "free" ? "without asking" : "after you allow each"), at most \(s.max) at a time")
                    .dateoText(.caption).foregroundStyle(Theme.fgMuted)
            }
            if view.openTasks > 0 {
                Text(view.openTasks == 1 ? "1 open task" : "\(view.openTasks) open tasks").dateoText(.caption).foregroundStyle(Theme.fgMuted)
            }
            if let error { Banner(tone: .danger, title: "The team was not changed.", message: error) }
            if members.isEmpty {
                Text("No session in the team. Start one with New session, Team.").dateoText(.caption).foregroundStyle(Theme.fgSubtle)
            } else {
                VStack(spacing: 0) {
                    ForEach(members, id: \.sessionId) { m in memberRow(m) }
                }
            }
        }
        .padding(.vertical, Dateo.space1)
        .confirmationDialog("Take \(confirmLeave.map { model.agentName($0.agent) } ?? "the session") out of \u{201C}\(t.name)\u{201D}?",
                            isPresented: Binding(get: { confirmLeave != nil }, set: { if !$0 { confirmLeave = nil } }),
                            titleVisibility: .visible, presenting: confirmLeave) { m in
            Button("Leave team", role: .destructive) { Task { await leave(m) } }
        } message: { _ in
            Text("The session leaves the team and is told. It keeps working on its own.")
        }
    }

    private func leaderLine(_ t: TeamView.Team, acting: TeamView.Team.Member?) -> String {
        var s = "Leader: \((t.leaderAgent ?? "").isEmpty ? "none chosen" : t.leaderAgent!)"
        if let a = acting, a.agent != t.leaderAgent { s += " (acting: \(a.agent))" }
        return s
    }

    private func memberRow(_ m: TeamView.Team.Member) -> some View {
        let peer = view.peers?.first { $0.sessionId == m.sessionId }
        let task = view.spawnedTask(m.sessionId)
        return HStack(alignment: .top, spacing: Dateo.space2) {
            AgentChip(agent: m.agent)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: Dateo.space1) {
                    StatusBadge(word: m.role, tone: m.role == "leader" ? .success : .neutral)
                    if task != nil { StatusBadge(word: "spawned", tone: .info) }
                    if let st = peer?.info?.state, !st.isEmpty { Text(st).dateoText(.caption).foregroundStyle(Theme.fgSubtle) }
                }
                if let title = task?.title, !title.isEmpty { Text(title).dateoText(.caption).foregroundStyle(Theme.fgMuted).lineLimit(2) }
                if let run = peer?.run?.title, !run.isEmpty { Text(run).dateoText(.caption).foregroundStyle(Theme.fgMuted).lineLimit(2) }
            }
            Spacer(minLength: 0)
            if canLead(m, spawned: task != nil) {
                Button { Task { await makeLeader(m) } } label: {
                    Text("Make leader").dateoText(.label)
                        .frame(minWidth: Theme.targetTouch, minHeight: Theme.targetTouch)
                        .contentShape(Rectangle())
                }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.brand)
                    .accessibilityLabel("Make \(model.agentName(m.agent)) the leader of \(view.team.name)")
            }
            if view.standing {
                Button { confirmLeave = m } label: {
                    Text("Leave").dateoText(.label)
                        .frame(minWidth: Theme.targetTouch, minHeight: Theme.targetTouch)
                        .contentShape(Rectangle())
                }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.danger)
                    .accessibilityLabel("Leave team \(view.team.name)")
            }
        }
        .padding(.vertical, Dateo.space1)
    }

    /// A running member that neither leads nor was spawned for a task can be made
    /// the leader, pinned: it stays leader, whatever its agent.
    private func canLead(_ m: TeamView.Team.Member, spawned: Bool) -> Bool {
        guard m.role != "leader", !spawned else { return false }
        return agents.contains { a in (a.sessions ?? []).contains { "cc-\($0.sessionId ?? "")" == m.sessionId } }
    }

    private func makeLeader(_ m: TeamView.Team.Member) async {
        await change {
            let body = try JSONEncoder().encode(JSONValue.object(["session_id": .string(m.sessionId), "pin": .bool(true)]))
            _ = try await model.client?.data("POST", teamPath + "/leader", body: body)
        }
    }

    private func add(_ s: SessionActivity) async {
        await change {
            let body = try JSONEncoder().encode(["session_id": "cc-\(s.sessionId ?? "")"])
            _ = try await model.client?.data("POST", teamPath + "/members", body: body)
        }
    }

    private func leave(_ m: TeamView.Team.Member) async {
        await change {
            let sid = m.sessionId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? m.sessionId
            _ = try await model.client?.data("DELETE", teamPath + "/members/" + sid)
        }
    }

    private func change(_ call: () async throws -> Void) async {
        do {
            try await call()
            error = nil
            Haptics.success()
        } catch {
            self.error = Problem.sentence(error.localizedDescription)
            Haptics.error()
        }
        changed()
    }
}

/// New team or Edit: name, agents, leader; when editing also how the leader
/// may start sessions on the team's agents.
private struct TeamForm: View {
    enum Target: Identifiable {
        case new
        case edit(TeamView)
        var id: String {
            switch self {
            case .new: return "new"
            case .edit(let t): return t.id
            }
        }
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var target: Target
    var agents: [String]
    var saved: () -> Void

    @State private var name = ""
    @State private var picked: Set<String> = []
    @State private var leader = ""
    @State private var spawnMode = "ask"
    @State private var spawnMax = 3
    @State private var busy = false
    @State private var error: String?

    private var editing: TeamView? { if case .edit(let t) = target { return t }; return nil }
    private var allAgents: [String] { Array(Set(agents).union(editing?.team.agents ?? [])).sorted() }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Shop…", text: $name).textInputAutocapitalization(.never).inputText()
                } header: { SectionHeader("Name") }
                .dateoRow()
                Section {
                    ForEach(allAgents, id: \.self) { a in
                        Button {
                            if picked.contains(a) { picked.remove(a); if leader == a { leader = "" } } else { picked.insert(a) }
                            Haptics.selection()
                        } label: {
                            HStack {
                                AgentChip(agent: a)
                                Spacer()
                                if picked.contains(a) { IconView(.check, size: 16).foregroundStyle(Theme.brand) }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(picked.contains(a) ? .isSelected : [])
                    }
                } header: { SectionHeader("Agents") }
                .dateoRow()
                Section {
                    Picker("Leader", selection: $leader) {
                        Text("No leader (phei picks one)").tag("")
                        ForEach(picked.sorted(), id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: { SectionHeader("Leader (leads whenever it has a session in the team)") }
                .dateoRow()
                if editing != nil {
                    Section {
                        Segmented(label: "How the leader starts sessions", selection: $spawnMode,
                                  options: [("ask", "Ask me first"), ("free", "Without asking")])
                        Stepper("At most \(spawnMax) at a time", value: $spawnMax, in: 1...20).dateoText(.table)
                    } header: { SectionHeader("The leader starts sessions on the team's agents") }
                    .dateoRow()
                }
                if let error {
                    Section { Banner(tone: .danger, title: "The team was not saved.", message: error) }.listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bgPage)
            .navigationTitle(editing.map { "Edit \($0.team.name)" } ?? "New team")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.dateoText(.label) }.noGlass()
                ToolbarItem(placement: .confirmationAction) {
                    Button(editing == nil ? "Create team" : "Save") { Task { await save() } }
                        .dateoText(.label)
                        .disabled(busy || name.trimmingCharacters(in: .whitespaces).isEmpty || picked.isEmpty)
                }.noGlass()
            }
            .dateoScreen()
            .onAppear {
                guard let t = editing?.team else { return }
                name = t.name
                picked = Set(t.agents ?? [])
                leader = t.leaderAgent ?? ""
                spawnMode = t.spawn?.mode ?? "ask"
                spawnMax = t.spawn?.max ?? 3
            }
        }
    }

    private func save() async {
        guard let client = model.client else { return }
        busy = true
        error = nil
        defer { busy = false }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        do {
            if let t = editing?.team {
                var body: [String: JSONValue] = [:]
                if trimmed != t.name { body["name"] = .string(trimmed) }
                if picked != Set(t.agents ?? []) { body["agents"] = .array(picked.sorted().map { .string($0) }) }
                if leader != (t.leaderAgent ?? "") { body["leaderAgent"] = .string(leader) }
                if spawnMode != (t.spawn?.mode ?? "ask") || spawnMax != (t.spawn?.max ?? 3) {
                    body["spawn"] = ["mode": .string(spawnMode), "max": .number(Double(spawnMax))]
                }
                let path = "/api/phei/teams/\(t.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? t.id)"
                _ = try await client.data("PATCH", path, body: try JSONEncoder().encode(JSONValue.object(body)))
            } else {
                let body: JSONValue = ["name": .string(trimmed), "agents": .array(picked.sorted().map { .string($0) }),
                                       "leaderAgent": .string(leader)]
                try await client.post("/api/phei/teams", body)
            }
            Haptics.success()
            saved()
            dismiss()
        } catch {
            self.error = error.localizedDescription
            Haptics.error()
        }
    }
}
