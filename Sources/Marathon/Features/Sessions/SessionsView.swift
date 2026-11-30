import SwiftUI

/// All sessions, running and ended, as the host worker reports them. Ended
/// sessions can be resumed or deleted (through the host worker).
struct SessionsView: View {
    @Environment(AppModel.self) private var model
    @State private var sessions: [StoredSession] = []
    @State private var workerConnected = true
    @State private var errors: [String: String] = [:]
    @State private var error: String?
    @State private var search = ""
    @State private var agentFilter = ""
    @State private var loaded = false
    @State private var job: HostJob?
    @State private var confirmDelete: StoredSession?

    private var agents: [String] { Array(Set(sessions.map(\.agent))).sorted() }

    private var shown: [StoredSession] {
        sessions.filter { s in
            (agentFilter.isEmpty || s.agent == agentFilter) &&
            (search.isEmpty || [s.label, s.cwd ?? "", s.gitBranch ?? "", s.agent].contains { $0.localizedCaseInsensitiveContains(search) })
        }
        .sorted { ($0.lastActivity ?? 0) > ($1.lastActivity ?? 0) }
    }

    var body: some View {
        List {
            if !workerConnected {
                Section { Label("No host worker is connected: resume and delete need `stackctl serve` on the host.", systemImage: "bolt.horizontal.circle")
                    .font(.callout).foregroundStyle(.orange) }
            }
            if let error { Section { Text(error).foregroundStyle(.red).font(.callout) } }
            ForEach(errors.sorted(by: { $0.key < $1.key }), id: \.key) { agent, msg in
                Text("\(agent): \(msg)").font(.caption).foregroundStyle(.red)
            }
            if let job { JobStatusRow(job: job) }
            ForEach(shown, id: \.key) { s in
                NavigationLink {
                    ChatView(agent: s.agent, session: s.id, title: s.label)
                } label: {
                    StoredSessionRow(session: s)
                }
                .disabled(s.id.isEmpty)
                .swipeActions {
                    if s.live == nil, !s.id.isEmpty, workerConnected {
                        Button("Delete", role: .destructive) { confirmDelete = s }
                        Button("Resume") { Task { await run("session_resume", s) } }.tint(.blue)
                    }
                }
            }
        }
        .searchable(text: $search, prompt: "Title, folder, branch")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Agent", selection: $agentFilter) {
                        Text("All agents").tag("")
                        ForEach(agents, id: \.self) { Text($0).tag($0) }
                    }
                } label: { Image(systemName: agentFilter.isEmpty ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill") }
            }
        }
        .overlay {
            if !loaded { ProgressView() }
            else if shown.isEmpty, error == nil { Notice(title: "No sessions", symbol: "list.bullet.rectangle") }
        }
        .confirmationDialog("Delete this session's transcript?", isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }),
                            titleVisibility: .visible, presenting: confirmDelete) { s in
            Button("Delete", role: .destructive) { Task { await run("session_delete", s) } }
        } message: { s in Text(s.label) }
        .navigationTitle("Sessions")
        .refreshable { await load() }
        .polling(every: 10) { await load() }
    }

    private func load() async {
        guard let client = model.client else { return }
        do {
            let r = try await client.get("/api/sessions", as: SessionsResponse.self)
            sessions = r.report?.sessions ?? []
            errors = r.report?.errors ?? [:]
            workerConnected = r.worker?.connected ?? false
            error = nil
        } catch {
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
            await load()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct StoredSessionRow: View {
    var session: StoredSession

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                if session.live != nil { Badge(text: "Live", color: .green, symbol: "dot.radiowaves.left.and.right") }
                Text(session.label).font(.subheadline.weight(.medium)).lineLimit(2)
            }
            HStack(spacing: 8) {
                Text(session.agent)
                Text(Format.folder(session.cwd ?? ""))
                if let b = session.gitBranch, !b.isEmpty { Label(b, systemImage: "arrow.triangle.branch") }
            }
            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            HStack(spacing: 8) {
                if let u = session.usage {
                    Text("\(Format.tokens(Double((u.input ?? 0) + (u.cacheWrite ?? 0)))) in · \(Format.tokens(Double(u.output ?? 0))) out")
                }
                if let p = session.prompts, p > 0 { Text("\(p) prompts") }
                Spacer()
                Text(Format.relative(seconds: session.lastActivity))
            }
            .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}
