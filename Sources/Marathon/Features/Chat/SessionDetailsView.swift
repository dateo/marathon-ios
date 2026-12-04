import SwiftUI

/// The Session tab of the web UI's pane beside a conversation: what the
/// session worked with, found in its conversation (SessionMedia): issues and
/// merge requests, files (they open in the file viewer), skills, MCP servers,
/// pictures and the pages its browser visited.
struct SessionDetailsView: View {
    let agent: String
    let session: String
    let cwd: String
    let media: SessionMedia
    /// Earlier messages are not loaded, so the lists may miss what they did.
    var partial = false
    @State private var picture: ChatPicture?

    var body: some View {
        List {
            if partial {
                Text("From the messages loaded; earlier ones are not counted.")
                    .font(.captionText).foregroundStyle(Theme.fgMuted)
                    .listRowBackground(Color.clear)
            }
            section("Issues and merge requests", .gitPullRequest, media.work.count, empty: "No issues or merge requests worked on.") {
                ForEach(media.work) { w in workRow(w) }
            }
            section("Files", .folder, media.files.count, empty: "No files read or changed yet.") {
                ForEach(media.files) { f in
                    NavigationLink { FileViewer(agent: agent, path: f.path) } label: {
                        HStack(spacing: Theme.space(2)) {
                            IconView(.fileText, size: 16).foregroundStyle(Theme.fgSubtle)
                            Text(shown(f.path)).font(.dataSmall).foregroundStyle(Theme.fg).lineLimit(2).truncationMode(.middle)
                            Spacer(minLength: 0)
                            ForEach(f.ops, id: \.self) { op in StatusBadge(word: op, tone: op == "read" ? .neutral : .info) }
                        }
                        .frame(minHeight: Theme.targetTouch - 8)
                    }
                    .accessibilityLabel("\(f.path), \(f.ops.joined(separator: ", "))")
                }
            }
            section("Skills", .sparkles, media.skills.count, empty: "No skills used.") {
                ForEach(media.skills) { k in
                    HStack(spacing: Theme.space(2)) {
                        Text(k.name).font(.tableText).lineLimit(1)
                        Spacer(minLength: 0)
                        if k.by.contains("you") { StatusBadge(word: "by you", tone: .info) }
                        Text("\(k.uses)×").font(.captionText).foregroundStyle(Theme.fgSubtle)
                    }
                }
            }
            section("MCP servers", .plug, media.mcps.count, empty: "No MCP servers called.") {
                ForEach(media.mcps) { m in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: Theme.space(2)) {
                            Text(m.server).font(.tableMedium).lineLimit(1)
                            Spacer(minLength: 0)
                            if m.errors > 0 { StatusBadge(word: "\(m.errors) failed", tone: .danger) }
                            Text(m.calls == 1 ? "1 call" : "\(m.calls) calls").font(.captionText).foregroundStyle(Theme.fgSubtle)
                        }
                        Text(m.tools.map { $0.calls > 1 ? "\($0.name) \($0.calls)×" : $0.name }.joined(separator: " · "))
                            .font(.captionText).foregroundStyle(Theme.fgMuted)
                    }
                }
            }
            section("Pictures", .image, media.pictures.count, empty: "No pictures yet.") {
                ChatPictureStrip(agent: agent, session: session, pictures: media.pictures, label: "Picture")
            }
            section("Pages", .globe, media.pages.count, empty: "No pages visited.") {
                ForEach(Array(media.pages.enumerated()), id: \.offset) { _, p in
                    let label = (p.title.isEmpty ? "" : p.title + " · ") + p.url
                    if Self.isPublic(p.url), let url = URL(string: p.url) {
                        Link(destination: url) { Text(label).font(.dataSmall).lineLimit(2) }
                    } else {
                        Text(label).font(.dataSmall).foregroundStyle(Theme.fgMuted).lineLimit(2)
                    }
                }
            }
        }
        .dateoList()
        .navigationTitle("Session")
        .navigationBarTitleDisplayMode(.inline)
        .dateoScreen()
    }

    @ViewBuilder
    private func section<C: View>(_ title: String, _ icon: Lucide, _ n: Int, empty: String, @ViewBuilder _ content: () -> C) -> some View {
        Section {
            if n == 0 {
                Text(empty).font(.captionText).foregroundStyle(Theme.fgMuted)
            } else {
                content()
            }
        } header: {
            HStack(spacing: Theme.space(2)) {
                IconView(icon, size: 14)
                SectionHeader(title)
                Spacer()
                Text("\(n)").font(.captionText)
            }
            .foregroundStyle(Theme.fgMuted)
        }
        .dateoRow()
    }

    @ViewBuilder private func workRow(_ w: WorkItem) -> some View {
        let badges = w.actions.filter { $0 != "viewed" && $0 != "linked" }
        let row = HStack(spacing: Theme.space(2)) {
            IconView(w.kind == "pr" || w.kind == "mr" ? (w.actions.contains("merged") ? .gitBranch : .gitPullRequest) : .circleDot, size: 16)
                .foregroundStyle(Theme.fgSubtle)
            VStack(alignment: .leading, spacing: 2) {
                Text(w.reference).font(.tableMedium).foregroundStyle(w.link != nil ? Theme.brand : Theme.fg).lineLimit(1)
                if let t = w.title, !t.isEmpty { Text(t).font(.captionText).foregroundStyle(Theme.fgMuted).lineLimit(2) }
            }
            Spacer(minLength: 0)
            ForEach(badges, id: \.self) { a in
                StatusBadge(word: a, tone: a == "created" || a == "merged" ? .success : .info)
            }
            if w.by.contains("you") { StatusBadge(word: "from you", tone: .neutral) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(w.kindWord) \(w.reference)\(w.title.map { ": \($0)" } ?? "")")
        if let url = w.link {
            Link(destination: url) { row }
        } else {
            row
        }
    }

    /// A path inside the session's folder without the folder.
    private func shown(_ path: String) -> String {
        let base = cwd.hasSuffix("/") ? cwd : cwd + "/"
        return !cwd.isEmpty && path.hasPrefix(base) ? String(path.dropFirst(base.count)) : path
    }

    /// Pages on the internet open in Safari; an agent's own (localhost, its
    /// container name) would not reach it from the phone.
    static func isPublic(_ url: String) -> Bool {
        guard let u = URL(string: url), let host = u.host, u.scheme == "http" || u.scheme == "https" else { return false }
        if ["localhost", "127.0.0.1", "0.0.0.0", "::1"].contains(host) { return false }
        return host.contains(".")
    }
}
