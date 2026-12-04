import Foundation

struct InboxResponse: Decodable, Sendable {
    var version: Int64
    var items: [InboxItem]
}

/// One request an agent waits for (broker/inbox.go `Item`). The app shows the
/// facts in lists and renders `a2ui` to answer it.
struct InboxItem: Decodable, Identifiable, Hashable, Sendable {
    var id: String
    var kind: String
    var agent: String
    var sessionId: String
    var cwd: String
    var created: Date
    var summary: String
    var status: String
    var error: String?
    var tool: String?
    var openItems: [String]?
    var background: Int?
    var urgency: String?
    /// Who asked: "phei" for questions phei put in the inbox.
    var source: String?
    var deadline: Date?
    /// The session's title or first prompt (empty when the stack does not know it).
    var sessionTitle: String?
    var a2ui: [JSONValue]

    enum CodingKeys: String, CodingKey {
        case id, kind, agent, sessionId, cwd, created, summary, status, error, tool, openItems, background, urgency, deadline, a2ui, source, sessionTitle
    }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        kind = try c.decode(String.self, forKey: .kind)
        agent = try c.decodeIfPresent(String.self, forKey: .agent) ?? ""
        sessionId = try c.decodeIfPresent(String.self, forKey: .sessionId) ?? ""
        cwd = try c.decodeIfPresent(String.self, forKey: .cwd) ?? ""
        created = try c.decodeIfPresent(Date.self, forKey: .created) ?? Date()
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        status = try c.decodeIfPresent(String.self, forKey: .status) ?? "pending"
        error = try c.decodeIfPresent(String.self, forKey: .error)
        tool = try c.decodeIfPresent(String.self, forKey: .tool)
        openItems = try c.decodeIfPresent([String].self, forKey: .openItems)
        background = try c.decodeIfPresent(Int.self, forKey: .background)
        urgency = try c.decodeIfPresent(String.self, forKey: .urgency)
        deadline = try c.decodeIfPresent(Date.self, forKey: .deadline)
        a2ui = try c.decodeIfPresent([JSONValue].self, forKey: .a2ui) ?? []
        source = try c.decodeIfPresent(String.self, forKey: .source)
        sessionTitle = try c.decodeIfPresent(String.self, forKey: .sessionTitle)
    }

    /// The session's name, or nil when the stack does not know it.
    var sessionName: String? { sessionTitle.flatMap { $0.isEmpty ? nil : $0 } }

    /// The kind as the web UI and stackctl name it (StatusBadge words).
    var badge: KindBadge { KindBadge(kind: kind, background: background ?? 0, open: openItems?.count ?? 0) }

    /// Waits for an answer: everything but a plain finished turn.
    var needsYou: Bool { kind != "idle" || (openItems?.count ?? 0) > 0 }

    /// Kept for notifications and banners.
    var kindLabel: String { badge.word }

    var folder: String { (cwd as NSString).lastPathComponent }
}

struct KindBadge {
    var word: String
    var tone: Tone
    var icon: Lucide?

    init(word: String, tone: Tone, icon: Lucide? = nil) {
        self.word = word
        self.tone = tone
        self.icon = icon
    }

    init(kind: String, background: Int = 0, open: Int = 0) {
        self = Self.make(kind: kind, background: background, open: open)
    }

    static func make(kind: String, background: Int, open: Int) -> KindBadge {
        switch kind {
        case "permission": return KindBadge(word: "Decision", tone: .warning, icon: .clock)
        case "question", "ask": return KindBadge(word: "Question", tone: .info, icon: .messageCircleQuestion)
        case "dialog": return KindBadge(word: "Startup question", tone: .warning, icon: .messageCircleQuestion)
        case "interrupted": return KindBadge(word: "Interrupted", tone: .danger, icon: .unplug)
        case "idle":
            if background > 0 { return KindBadge(word: "Background", tone: .info, icon: .hourglass) }
            if open > 0 { return KindBadge(word: open == 1 ? "1 open point" : "\(open) open points", tone: .warning, icon: .listChecks) }
            return KindBadge(word: "Idle", tone: .success)
        default: return KindBadge(word: kind, tone: .neutral)
        }
    }
}
