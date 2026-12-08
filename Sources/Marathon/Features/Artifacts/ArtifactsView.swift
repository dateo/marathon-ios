import SwiftUI

// MARK: - Models (`/api/artifacts`)

struct ArtifactsResponse: Decodable, Sendable {
    struct AgentRow: Decodable, Identifiable, Hashable, Sendable {
        var agent: String
        var account: String?
        var name: String?
        /// The agent's relay reports artifacts (`artifacts` feature).
        var ready: Bool?
        var id: String { agent }
    }
    var artifacts: [Artifact]?
    var agents: [AgentRow]?
}

struct Artifact: Decodable, Identifiable, Hashable, Sendable {
    struct File: Decodable, Hashable, Sendable { var path: String; var bytes: Int? }
    struct Touch: Decodable, Hashable, Sendable {
        var at: Date?
        var agent: String?
        var account: String?
        var session: String?
        var action: String?
        var version: String?
    }
    var slug: String
    var title: String?
    var url: String?
    var version: String?
    var contentVersion: String?
    var agent: String?
    var account: String?
    var updated: Date?
    var files: [File]?
    /// The copy is older than the latest version heard of.
    var stale: Bool?
    var history: [Touch]?

    var id: String { slug }
    var label: String { (title?.isEmpty == false ? title : nil) ?? slug }
}

struct ArtifactDetail: Decodable, Sendable {
    var artifact: Artifact
    /// The signed link of the sandboxed local copy (one hour), relative to the broker.
    var view: String?
}

// MARK: - Library

/// The artifact library: the published artifacts of every account in the
/// stack, copied by the agents' relays when a session publishes or reads one.
/// Each opens as its local copy, without signing in anywhere else.
struct ArtifactsView: View {
    @Environment(AppModel.self) private var model
    @State private var data: ArtifactsResponse?
    @State private var error: String?
    @State private var search = ""
    @State private var importing: String?
    @State private var started: String?

    var body: some View {
        let all = (data?.artifacts ?? []).sorted { ($0.updated ?? .distantPast) > ($1.updated ?? .distantPast) }
        let needle = search.trimmingCharacters(in: .whitespaces)
        let shown = needle.isEmpty ? all : all.filter {
            $0.label.localizedCaseInsensitiveContains(needle) || ($0.account ?? "").localizedCaseInsensitiveContains(needle)
                || ($0.agent ?? "").localizedCaseInsensitiveContains(needle)
        }
        List {
            if let error {
                Banner.error("The library could not be loaded.", error) { await load() }.listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            if let started {
                Banner(tone: .info, title: "Reading the artifacts of \(model.agentName(started)).",
                       message: "A session in the agent lists its account's artifacts and reads each once; they appear here as it goes.")
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            if !shown.isEmpty {
                Section {
                    ForEach(shown) { a in
                        NavigationLink { ArtifactDetailView(slug: a.slug) } label: { ArtifactRow(artifact: a) }
                    }
                } header: { SectionHeader(needle.isEmpty ? "\(all.count) artifacts" : "\(shown.count) of \(all.count)") }
                .dateoRow()
            }
            let agents = data?.agents ?? []
            if !agents.isEmpty {
                Section {
                    ForEach(agents) { a in
                        HStack(spacing: Dateo.space2) {
                            VStack(alignment: .leading, spacing: 0) {
                                AgentChip(agent: a.agent)
                                if let acc = a.account, !acc.isEmpty {
                                    Text(acc).dateoText(.caption).foregroundStyle(Theme.fgSubtle).lineLimit(1)
                                }
                            }
                            Spacer(minLength: 0)
                            if a.ready == true {
                                Button { Task { await importAll(a.agent) } } label: {
                                    ButtonLabel("Add its artifacts", icon: .plus, busy: importing == a.agent)
                                }
                                .buttonStyle(DateoButtonStyle(role: .standard, fullWidth: false))
                                .disabled(importing != nil)
                            } else {
                                StatusBadge(word: "Recreate to report", tone: .neutral)
                            }
                        }
                        .frame(minHeight: Theme.targetTouch)
                    }
                } header: { SectionHeader("Accounts") } footer: {
                    Text("Add its artifacts starts a session in the agent that reads its account's artifacts once. It changes nothing in the original.")
                        .dateoText(.caption)
                }
                .dateoRow()
            }
        }
        .dateoList()
        .safeAreaInset(edge: .top, spacing: 0) { SearchField(prompt: "Title, account or agent…", text: $search) }
        .overlay {
            if data == nil, let error {
                EmptyState(errorTitle: "The library could not be loaded", error: error) { await load() }
            } else if data == nil {
                LoadingSkeleton()
            } else if data != nil, all.isEmpty {
                EmptyState(icon: .library, title: "No artifacts yet",
                           message: "When a session publishes or reads an artifact, a copy lands here. Or add an account's artifacts below.")
            }
        }
        .refreshable { await load() }
        .polling(every: 15) { await load() }
        .navigationTitle("Artifacts")
        .dateoScreen()
    }

    private func load() async {
        guard let client = model.client else { return }
        do {
            data = try await client.get("/api/artifacts", as: ArtifactsResponse.self)
            error = nil
        } catch {
            if (error as? BrokerError)?.isUnauthorized == true { model.sessionEnded(); return }
            if case .http(404, _)? = error as? BrokerError {
                self.error = "This stack has no artifact library yet. Update the stack, then try again."
            } else {
                self.error = error.localizedDescription
            }
        }
    }

    /// `POST /api/artifacts/import`.
    private func importAll(_ agent: String) async {
        importing = agent
        defer { importing = nil }
        do {
            try await model.client?.post("/api/artifacts/import", ["agent": agent])
            started = agent
            Haptics.success()
        } catch {
            self.error = error.localizedDescription
            Haptics.error()
        }
    }
}

private struct ArtifactRow: View {
    var artifact: Artifact
    var body: some View {
        VStack(alignment: .leading, spacing: Dateo.space1) {
            HStack(spacing: Dateo.space2) {
                Text(artifact.label).dateoText(.label).foregroundStyle(Theme.fg).lineLimit(2)
                Spacer(minLength: 0)
                if artifact.stale == true { StatusBadge(word: "Older copy", tone: .warning) }
            }
            HStack(spacing: Dateo.space2) {
                if let a = artifact.agent, !a.isEmpty { AgentChip(agent: a) }
                Text(Format.relative(artifact.updated)).dateoText(.caption).foregroundStyle(Theme.fgSubtle)
            }
            if let acc = artifact.account, !acc.isEmpty {
                Text(acc).dateoText(.caption).foregroundStyle(Theme.fgSubtle).lineLimit(1)
            }
        }
        .padding(.vertical, Dateo.space1)
    }
}

// MARK: - One artifact

struct ArtifactDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let slug: String
    @State private var detail: ArtifactDetail?
    @State private var error: String?
    @State private var showInfo = false
    @State private var forgetting = false
    @State private var confirmForget = false

    var body: some View {
        Group {
            if let error {
                EmptyState(errorTitle: "This artifact cannot be shown", error: error) { await load() }
            } else if let d = detail {
                if let v = d.view, let base = model.client?.config.baseURL, let url = URL(string: v, relativeTo: base)?.absoluteURL {
                    SandboxedPage(url: url)
                } else {
                    ScrollView { facts(d.artifact).padding(Dateo.space4) }
                }
            } else {
                IconView(.loaderCircle, size: 24, spinning: true, delayed: true).foregroundStyle(Theme.fgMuted)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bgPage)
        .confirmationDialog("Forget the copy of \u{201C}\(detail?.artifact.label ?? "this artifact")\u{201D}?",
                            isPresented: $confirmForget, titleVisibility: .visible) {
            Button("Forget the copy", role: .destructive) { Task { await forget() } }
        } message: {
            Text("Removes marathon's copy only; the original stays.")
        }
        .navigationTitle(detail?.artifact.label ?? "Artifact")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if detail != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showInfo = true } label: { IconButtonLabel(icon: .info) }.accessibilityLabel("About this artifact")
                }.noGlass()
            }
        }
        .sheet(isPresented: $showInfo) {
            NavigationStack {
                ScrollView { if let d = detail { facts(d.artifact).padding(Dateo.space4) } }
                    .background(Theme.bgPage)
                    .navigationTitle("About")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { showInfo = false } }.noGlass() }
                    .dateoScreen()
            }
            .presentationDetents([.medium, .large])
        }
        .dateoScreen()
        .task { await load() }
    }

    private func facts(_ a: Artifact) -> some View {
        VStack(alignment: .leading, spacing: Dateo.space4) {
            if a.stale == true {
                Banner(tone: .warning, title: "This copy is older than the artifact.",
                       message: "A session changed it since the library copied it. The copy updates when a session reads it again.")
            }
            Card {
                fact("Last touched by") { if let ag = a.agent { AgentChip(agent: ag) } }
                if let acc = a.account, !acc.isEmpty { fact("Account") { Text(acc).dateoText(.table) } }
                fact("Updated") { Text(Format.absolute(a.updated)).dateoText(.table) }
                if let v = a.contentVersion ?? a.version { fact("Version of the copy") { Text(v).dateoText(.data).lineLimit(1) } }
                if let files = a.files, !files.isEmpty {
                    fact("Files") {
                        Text(files.map(\.path).joined(separator: ", ")).dateoText(.data).lineLimit(4)
                    }
                }
                if let u = a.url, let url = URL(string: u) {
                    Link(destination: url) { ButtonLabel("Open the original", icon: .externalLink) }
                        .buttonStyle(.standard)
                }
            }
            if let h = a.history, !h.isEmpty {
                SectionHeader("History")
                Card {
                    ForEach(Array(h.reversed().enumerated()), id: \.offset) { _, t in
                        HStack(spacing: Dateo.space2) {
                            StatusBadge(word: t.action ?? "touched", tone: t.action == "published" || t.action == "edited" ? .info : .neutral)
                            if let ag = t.agent { AgentChip(agent: ag) }
                            Spacer(minLength: 0)
                            Text(Format.relative(t.at)).dateoText(.caption).foregroundStyle(Theme.fgSubtle)
                        }
                    }
                }
            }
            if model.isAdmin {
                Button { confirmForget = true } label: { ButtonLabel("Forget the copy", icon: .trash2, busy: forgetting) }
                    .buttonStyle(.dangerOutline)
                    .disabled(forgetting)
                Text("Removes marathon's copy only; the original stays.")
                    .dateoText(.caption).foregroundStyle(Theme.fgMuted)
            }
        }
    }

    private func fact<C: View>(_ label: String, @ViewBuilder _ value: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).dateoText(.caption).foregroundStyle(Theme.fgMuted)
            value()
        }
    }

    private func load() async {
        guard let client = model.client else { return }
        let path = "/api/artifacts/" + (slug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? slug)
        do {
            detail = try await client.get(path, as: ArtifactDetail.self)
            error = nil
        } catch {
            if (error as? BrokerError)?.isUnauthorized == true { model.sessionEnded(); return }
            self.error = error.localizedDescription
        }
    }

    /// `DELETE /api/artifacts/{slug}` (admins).
    private func forget() async {
        forgetting = true
        defer { forgetting = false }
        let path = "/api/artifacts/" + (slug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? slug)
        do {
            _ = try await model.client?.data("DELETE", path)
            Haptics.success()
            showInfo = false
            dismiss()
        } catch {
            self.error = error.localizedDescription
            Haptics.error()
        }
    }
}
