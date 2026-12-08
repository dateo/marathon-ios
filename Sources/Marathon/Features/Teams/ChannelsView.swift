import SwiftUI

/// Channels: how phei reaches you (`GET /api/phei/channels`). Read-only, as on
/// the web; adding a channel is done in the stack directory on the host.
struct ChannelsView: View {
    @Environment(AppModel.self) private var model
    @State private var channels: [JSONValue] = []
    @State private var questionMode = ""
    @State private var error: String?
    @State private var loading = true

    var body: some View {
        List {
            Section {
                Text("How phei reaches you. \(channels.count == 1 ? "1 channel" : "\(channels.count) channels") running; question mode \(questionMode.isEmpty ? "?" : questionMode).")
                    .dateoText(.caption).foregroundStyle(Theme.fgMuted)
            }
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
            if let error {
                Banner(tone: .danger, title: "phei did not answer.", message: error).listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            Section {
                if loading && channels.isEmpty {
                    Text("Asking phei…").dateoText(.table).foregroundStyle(Theme.fgMuted)
                }
                ForEach(Array(channels.enumerated()), id: \.offset) { _, c in
                    let name = c["name"]?.string ?? "?"
                    VStack(alignment: .leading, spacing: Dateo.space1) {
                        HStack(spacing: Dateo.space2) {
                            Text(name).dateoText(.label).foregroundStyle(Theme.fg)
                            let reach = Self.reach(name)
                            StatusBadge(word: reach.word, tone: reach.tone)
                        }
                        let caps = Self.capabilities(c["capabilities"])
                        if !caps.isEmpty { Text(caps).dateoText(.caption).foregroundStyle(Theme.fgMuted) }
                    }
                    .padding(.vertical, Dateo.space1)
                }
            } header: { SectionHeader("Running now") }
            .dateoRow()
            Section {
                Text("Edit phei/channels.yaml and phei/phei.env in the stack directory (both stay out of git), then apply on the host:")
                    .dateoText(.caption).foregroundStyle(Theme.fgMuted)
                CodeBlock(code: "./scripts/phei-config.py && docker compose up -d --force-recreate phei", language: "shell")
                Text("External clouds are never used for local agents.").dateoText(.caption).foregroundStyle(Theme.fgMuted)
            } header: { SectionHeader("Add a channel") }
            .dateoRow()
        }
        .dateoList()
        .overlay {
            if !loading, channels.isEmpty, error == nil {
                EmptyState(icon: .radioTower, title: "No channels", message: "phei runs no channel, not even its inbox.")
            }
        }
        .navigationTitle("Channels")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { Task { await load() } } label: { IconView(.refreshCw, size: 20) }.accessibilityLabel("Refresh")
            }.noGlass()
        }
        .refreshable { await load() }
        .task { await load() }
        .dateoScreen()
    }

    private func load() async {
        guard let client = model.client else { return }
        loading = true
        defer { loading = false }
        do {
            let r = try await client.get("/api/phei/channels", as: JSONValue.self)
            channels = r["channels"]?.array ?? []
            questionMode = r["questionMode"]?.string ?? ""
            error = nil
        } catch {
            if (error as? BrokerError)?.isUnauthorized == true { model.sessionEnded(); return }
            self.error = error.localizedDescription
        }
    }

    /// Where a channel's messages go: our own infrastructure, a cloud outside it, or unknown.
    static func reach(_ name: String) -> (word: String, tone: Tone) {
        switch name.lowercased() {
        case "inbox", "log", "matrix", "rocketchat", "mail": return ("internal", .success)
        case "teams", "outlook", "microsoft", "slack", "signal", "whatsapp": return ("external cloud", .warning)
        default: return ("unknown", .neutral)
        }
    }

    static func capabilities(_ c: JSONValue?) -> String {
        let labels: [(String, String)] = [("buttons", "buttons"), ("freeText", "free text"), ("forms", "forms"), ("threads", "threads"),
                                         ("editInPlace", "edits in place"), ("inbound", "answers back"), ("secure", "secure")]
        return labels.filter { c?[$0.0]?.bool == true }.map(\.1).joined(separator: " · ")
    }
}
