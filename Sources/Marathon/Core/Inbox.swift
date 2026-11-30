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
    var deadline: Date?
    var a2ui: [JSONValue]

    enum CodingKeys: String, CodingKey {
        case id, kind, agent, sessionId, cwd, created, summary, status, error, tool, openItems, background, urgency, deadline, a2ui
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
    }

    var kindLabel: String { Self.label(kind: kind, background: background ?? 0, open: openItems?.count ?? 0) }

    static func label(kind: String, background: Int = 0, open: Int = 0) -> String {
        switch kind {
        case "permission": return "Permission"
        case "question", "ask": return "Question"
        case "idle":
            if background > 0 { return "Background" }
            return open > 0 ? "\(open) open" : "Turn finished"
        case "interrupted": return "Interrupted"
        case "dialog": return "Startup question"
        default: return kind.capitalized
        }
    }

    var symbol: String {
        switch kind {
        case "permission": return "lock.shield"
        case "question", "ask": return "questionmark.bubble"
        case "idle": return (background ?? 0) > 0 ? "hourglass" : "checkmark.bubble"
        case "interrupted": return "exclamationmark.arrow.circlepath"
        case "dialog": return "rectangle.and.hand.point.up.left"
        default: return "tray"
        }
    }

    /// Needs an answer before the agent can go on (as opposed to a finished turn).
    var isBlocking: Bool { ["permission", "question", "ask", "dialog"].contains(kind) }

    var folder: String { (cwd as NSString).lastPathComponent }
}
