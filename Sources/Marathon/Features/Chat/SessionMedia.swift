import Foundation

/// What a session worked with, from its conversation's entries, as the web
/// UI's Session tab finds it (lib/sessionmedia.js, lib/workitems.js): the
/// issues and merge requests it worked on, the files it read and changed, the
/// skills it used, the MCP servers it called, its pictures and the pages its
/// browser visited.
struct SessionMedia {
    struct File: Identifiable, Hashable { var path: String; var ops: [String]; var ts: String?; var id: String { path } }
    struct Skill: Identifiable, Hashable { var name: String; var uses: Int; var by: [String]; var id: String { name } }
    struct MCPTool: Hashable { var name: String; var calls: Int }
    struct MCP: Identifiable, Hashable { var server: String; var calls: Int; var errors: Int; var tools: [MCPTool]; var id: String { server } }
    struct PageVisit: Identifiable, Hashable { var url: String; var title: String; var id: String { url } }

    var pictures: [ChatPicture] = []
    var files: [File] = []
    var pages: [PageVisit] = []
    var skills: [Skill] = []
    var mcps: [MCP] = []
    var work: [WorkItem] = []

    var isEmpty: Bool { pictures.isEmpty && files.isEmpty && pages.isEmpty && skills.isEmpty && mcps.isEmpty && work.isEmpty }

    static let fileOps = ["Read": "read", "Write": "written", "Edit": "edited", "MultiEdit": "edited", "NotebookEdit": "edited"]
    static let browserTool = try! NSRegularExpression(pattern: "^mcp__(playwright|chrome-devtools[\\w-]*)__")
    static let mcpTool = try! NSRegularExpression(pattern: "^mcp__(.+?)__(.+)$")
    static let resourceTools = ["ListMcpResourcesTool": "list resources", "ReadMcpResourceTool": "read resource"]

    init(_ entries: [ChatEntry]) {
        var results: [String: ChatEntry] = [:]
        for e in entries where e.kind == "result" { if let t = e.tool { results[t] = e } }
        var files: [String: File] = [:], fileOrder: [String] = []
        var skills: [String: Skill] = [:], skillOrder: [String] = []
        var mcps: [String: MCP] = [:], mcpOrder: [String] = []

        func useSkill(_ name: String, _ by: String) {
            if skills[name] == nil { skills[name] = Skill(name: name, uses: 0, by: []); skillOrder.append(name) }
            skills[name]!.uses += 1
            if !skills[name]!.by.contains(by) { skills[name]!.by.append(by) }
        }

        for e in entries {
            if e.kind == "marker", e.skill == true {
                var name = e.text ?? ""
                if let r = name.range(of: "^Command\\s+/?", options: .regularExpression) { name.removeSubrange(r) }
                name = name.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { useSkill(name, "you") }
                continue
            }
            if e.kind == "user", let imgs = e.images, !imgs.isEmpty {
                pictures += imgs.map { ChatPicture(ref: $0.ref, caption: "Your picture") }
                continue
            }
            guard e.kind == "tool" else { continue }
            let name = e.name ?? ""
            let r = results[e.id]
            let browser = Self.matches(Self.browserTool, name)
            for img in r?.images ?? [] { pictures.append(ChatPicture(ref: img.ref, caption: e.title ?? name)) }
            if let op = Self.fileOps[name] {
                let p = Self.field(e.detail, "file_path").isEmpty ? Self.field(e.detail, "notebook_path") : Self.field(e.detail, "file_path")
                if !p.isEmpty {
                    if files[p] == nil { files[p] = File(path: p, ops: [], ts: e.ts); fileOrder.append(p) }
                    if !files[p]!.ops.contains(op) { files[p]!.ops.append(op) }
                    files[p]!.ts = e.ts
                }
            }
            if browser {
                var url = r?.page?.url ?? ""
                if url.isEmpty, name.hasSuffix("browser_navigate") || name.hasSuffix("navigate_page") || name.hasSuffix("new_page") {
                    url = Self.field(e.detail, "url")
                }
                if !url.isEmpty, pages.last?.url != url { pages.append(PageVisit(url: url, title: r?.page?.title ?? "")) }
            }
            if name == "Skill" {
                let s = Self.field(e.detail, "skill")
                if !s.isEmpty, r?.error != true { useSkill(s, "agent") }
            }
            var server = "", tool = ""
            if let m = Self.groups(Self.mcpTool, name), m.count == 3 { server = m[1]; tool = m[2] }
            else if let t = Self.resourceTools[name] { server = Self.field(e.detail, "server"); tool = t }
            if !server.isEmpty {
                if mcps[server] == nil { mcps[server] = MCP(server: server, calls: 0, errors: 0, tools: []); mcpOrder.append(server) }
                mcps[server]!.calls += 1
                if r?.error == true { mcps[server]!.errors += 1 }
                if let i = mcps[server]!.tools.firstIndex(where: { $0.name == tool }) { mcps[server]!.tools[i].calls += 1 }
                else { mcps[server]!.tools.append(MCPTool(name: tool, calls: 1)) }
            }
        }
        self.files = fileOrder.compactMap { files[$0] }
        self.skills = skillOrder.compactMap { skills[$0] }
        self.mcps = mcpOrder.compactMap { mcps[$0] }
        self.work = WorkItem.find(in: entries, results: results)
    }

    // MARK: Helpers

    /// A string field of a tool's input JSON, also when the relay cut it short.
    static func field(_ detail: String?, _ name: String) -> String {
        guard let detail, !detail.isEmpty else { return "" }
        if let d = detail.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            return o[name] as? String ?? ""
        }
        let esc = NSRegularExpression.escapedPattern(for: name)
        guard let re = try? NSRegularExpression(pattern: "\"\(esc)\"\\s*:\\s*\"((?:[^\"\\\\]|\\\\.)*)\""),
              let g = groups(re, detail), g.count > 1 else { return "" }
        if let d = "\"\(g[1])\"".data(using: .utf8), let s = try? JSONSerialization.jsonObject(with: d, options: .fragmentsAllowed) as? String {
            return s
        }
        return g[1]
    }

    /// A number field of a tool's input (`"pullNumber": 64`), also when cut short.
    static func numberField(_ detail: String?, _ name: String) -> String {
        guard let detail, !detail.isEmpty else { return "" }
        if let d = detail.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            if let n = o[name] as? NSNumber, !(o[name] is String) { return n.stringValue }
            return ""
        }
        let esc = NSRegularExpression.escapedPattern(for: name)
        guard let re = try? NSRegularExpression(pattern: "\"\(esc)\"\\s*:\\s*(\\d+)"), let g = groups(re, detail), g.count > 1 else { return "" }
        return g[1]
    }

    static func matches(_ re: NSRegularExpression, _ s: String) -> Bool {
        re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }

    /// The first match's groups (0 is the whole match; a missing group is "").
    static func groups(_ re: NSRegularExpression, _ s: String) -> [String]? {
        guard let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" }
    }
}

/// An issue, work item, merge request or pull request a session worked on.
struct WorkItem: Identifiable, Hashable {
    var kind: String // issue | pr | mr | work item
    var host: String
    var project: String
    var number: String
    var key: String?
    var url: String?
    var title: String?
    var actions: [String] = []
    var by: [String] = []

    var id: String { "\(kind)|\(project)|\(number)".lowercased() }

    /// "dateo/marathon#64", "group/app!12" or the Jira key.
    var reference: String {
        if let key { return key }
        return project + (kind == "mr" ? "!" : "#") + number
    }

    /// The item's link; GitHub's can be built from what the MCP call named.
    var link: URL? {
        if let url { return URL(string: url) }
        if host == "github.com" { return URL(string: "https://github.com/\(project)/\(kind == "pr" ? "pull" : "issues")/\(number)") }
        return nil
    }

    var kindWord: String {
        switch kind {
        case "pr": return "Pull request"
        case "mr": return "Merge request"
        case "work item": return "Work item"
        default: return "Issue"
        }
    }

    struct Ref { var kind: String; var host: String; var project: String; var number: String; var key: String?; var url: String? }

    private struct LinkRule { var re: NSRegularExpression; var kind: ([String]) -> String; var jira = false }

    private static let links: [LinkRule] = [
        LinkRule(re: try! NSRegularExpression(pattern: "https?://(github\\.com)/([\\w.-]+/[\\w.-]+)/(pull|issues)/(\\d+)"),
                 kind: { $0[3] == "pull" ? "pr" : "issue" }),
        LinkRule(re: try! NSRegularExpression(pattern: "https?://([\\w.-]+(?::\\d+)?)/((?:[\\w.-]+/)+?[\\w.-]+)/-/(merge_requests|issues|work_items)/(\\d+)"),
                 kind: { ["merge_requests": "mr", "issues": "issue", "work_items": "work item"][$0[3]] ?? "issue" }),
        LinkRule(re: try! NSRegularExpression(pattern: "https?://(dev\\.azure\\.com)/([\\w.%-]+/[\\w.%-]+)/(?:_workitems/edit|_git/[\\w.%-]+/(pullrequest))/(\\d+)"),
                 kind: { $0[3].isEmpty ? "work item" : "pr" }),
        LinkRule(re: try! NSRegularExpression(pattern: "https?://([\\w.-]+(?::\\d+)?)/browse/(([A-Z][A-Z0-9_]+)-(\\d+))(?![\\w-])"),
                 kind: { _ in "issue" }, jira: true),
    ]

    /// The items linked in a text, in the order they appear.
    static func refs(in text: String?) -> [Ref] {
        guard let text, !text.isEmpty else { return [] }
        var out: [(Int, Ref)] = []
        let all = NSRange(text.startIndex..., in: text)
        for l in links {
            for m in l.re.matches(in: text, range: all) {
                let g = (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: text).map { String(text[$0]) } ?? "" }
                if l.jira {
                    out.append((m.range.location, Ref(kind: "issue", host: g[1], project: g[3], number: g[4], key: g[2], url: g[0])))
                } else {
                    out.append((m.range.location, Ref(kind: l.kind(g), host: g[1], project: g[2].removingPercentEncoding ?? g[2], number: g[4], url: g[0])))
                }
            }
        }
        return out.sorted { $0.0 < $1.0 }.map(\.1)
    }

    private static let mcp = try! NSRegularExpression(pattern: "^mcp__(github|gitlab)[\\w-]*__(.+)$")
    private static let many = try! NSRegularExpression(pattern: "^(list|search|my)_|_list$")
    private static let creates = try! NSRegularExpression(pattern: "\\b(gh\\s+(pr|issue)\\s+create|glab\\s+(mr|issue)\\s+create|az\\s+repos\\s+pr\\s+create)\\b")

    private static func has(_ s: String, _ pattern: String) -> Bool { s.range(of: pattern, options: .regularExpression) != nil }

    /// What a tool did to the item, from its name.
    private static func action(_ tool: String, _ detail: String?) -> String {
        let t = tool.lowercased()
        if has(t, "merge_(pull|merge)_request|accept_merge") { return "merged" }
        if has(t, "^create_(pull_request|merge_request|issue)$") || (has(t, "_write$") && SessionMedia.field(detail, "method") == "create") { return "created" }
        if has(t, "(^add_|^create_|^resolve_|reply|review_write)") && has(t, "(comment|note|reply|thread|review|discussion)") { return "commented" }
        if has(t, "(update|_write$|assign|request_copilot|^close|^reopen)") { return "updated" }
        return "viewed"
    }

    /// The item an MCP call names in its arguments.
    private static func mcpRef(_ server: String, _ tool: String, _ detail: String?) -> Ref? {
        func num(_ names: String...) -> String {
            for n in names {
                let s = SessionMedia.field(detail, n)
                if !s.isEmpty { return s }
                let v = SessionMedia.numberField(detail, n)
                if !v.isEmpty { return v }
            }
            return ""
        }
        let t = tool.lowercased()
        if server == "github" {
            let owner = SessionMedia.field(detail, "owner"), repo = SessionMedia.field(detail, "repo")
            guard !owner.isEmpty, !repo.isEmpty else { return nil }
            let pr = has(t, "pull_request") ? num("pullNumber", "pull_number") : ""
            let issue = has(t, "issue") ? num("issue_number", "issueNumber") : ""
            guard !pr.isEmpty || !issue.isEmpty else { return nil }
            return Ref(kind: pr.isEmpty ? "issue" : "pr", host: "github.com", project: "\(owner)/\(repo)", number: pr.isEmpty ? issue : pr)
        }
        var project = SessionMedia.field(detail, "project_id")
        if project.isEmpty { project = SessionMedia.numberField(detail, "project_id") }
        guard !project.isEmpty else { return nil }
        let mr = has(t, "merge_request|^mr_") ? num("merge_request_iid", "mr_iid") : ""
        let issue = has(t, "issue") ? num("issue_iid") : ""
        let work = has(t, "work_item") ? num("work_item_iid", "iid") : ""
        guard !mr.isEmpty || !issue.isEmpty || !work.isEmpty else { return nil }
        let kind = !mr.isEmpty ? "mr" : !issue.isEmpty ? "issue" : "work item"
        return Ref(kind: kind, host: "gitlab", project: project.removingPercentEncoding ?? project,
                   number: !mr.isEmpty ? mr : !issue.isEmpty ? issue : work)
    }

    /// In the order the session first touched them.
    static func find(in entries: [ChatEntry], results: [String: ChatEntry]) -> [WorkItem] {
        var items: [String: WorkItem] = [:], order: [String] = []
        func touch(_ ref: Ref, _ act: String, _ by: String, _ title: String? = nil) {
            let id = "\(ref.kind)|\(ref.project)|\(ref.number)".lowercased()
            if items[id] == nil {
                items[id] = WorkItem(kind: ref.kind, host: ref.host, project: ref.project, number: ref.number, key: ref.key)
                order.append(id)
            }
            var it = items[id]!
            if let u = ref.url, it.url == nil { it.url = u }
            if ref.host != "gitlab", it.host == "gitlab" { it.host = ref.host }
            if let title, !title.isEmpty, it.title == nil { it.title = title }
            if !it.actions.contains(act) { it.actions.append(act) }
            if !it.by.contains(by) { it.by.append(by) }
            items[id] = it
        }
        for e in entries {
            if e.kind == "user" {
                for r in refs(in: e.text) { touch(r, "linked", "you") }
                continue
            }
            guard e.kind == "tool" else { continue }
            let r = results[e.id]
            if r?.error == true { continue }
            let name = e.name ?? ""
            if let g = SessionMedia.groups(mcp, name), g.count == 3 {
                let server = g[1], tool = g[2]
                if SessionMedia.matches(many, tool) { continue }
                let act = action(tool, e.detail)
                let named = mcpRef(server, tool, e.detail)
                let answered = refs(in: r?.text).first { x in named == nil || (x.kind == named!.kind && x.number == named!.number) }
                var ref = named
                if let a = answered {
                    ref = Ref(kind: a.kind, host: a.host, project: a.project, number: a.number, key: a.key ?? named?.key, url: a.url)
                }
                if let ref { touch(ref, act, "agent", SessionMedia.field(r?.text, "title")) }
                continue
            }
            if name == "Bash" {
                let cmd = SessionMedia.field(e.detail, "command")
                for ref in refs(in: cmd) { touch(ref, "viewed", "agent") }
                if SessionMedia.matches(creates, cmd), let made = refs(in: r?.text).first { touch(made, "created", "agent") }
                continue
            }
            for ref in refs(in: e.detail) { touch(ref, "viewed", "agent") }
        }
        return order.compactMap { items[$0] }
    }
}
