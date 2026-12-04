import Foundation

// Shapes of the broker's UI API (docs/developer/broker-api.md). Optional
// wherever the broker omits a field or sends null. Integer times are Unix
// seconds; `Date` fields are RFC3339 strings (zero time = never).

// MARK: - /api/activity

struct ActivityResponse: Decodable, Sendable {
    var agents: [AgentActivity]
}

struct AgentActivity: Decodable, Identifiable, Hashable, Sendable {
    var agent: String
    var identity: [String: String]?
    var sessions: [SessionActivity]?
    var features: [String]?
    var connected: Bool?
    var runs: [Run]?
    /// A local-model agent on the stack's own model server.
    var local: Bool?
    /// The local model in use ("" when the model server does not answer).
    var model: String?
    /// Sessions a container restart stopped, to resume or forget.
    var restarted: [RestartedSession]?
    /// The name and icon an admin gave the agent (broker/agentlook.go).
    var look: AgentLook?

    var id: String { agent }
    var isLocal: Bool { local == true }
    /// Signed in to its account (local agents need no account).
    var needsLogin: Bool { connected == true && !isLocal && (identity?["email"] ?? "").isEmpty }
    var email: String { identity?["email"] ?? identity?["label"] ?? "" }
    func has(_ feature: String) -> Bool { features?.contains(feature) ?? false }
}

/// `look` in /api/activity: `name` (empty: the agent's id), `icon` (`""`,
/// a brand logo or `ai`) and where the name comes from
/// (`set` on the Agents page, `env` from `AGENT_N_LABEL`).
struct AgentLook: Codable, Hashable, Sendable {
    var name: String?
    var icon: String?
    var from: String?

    var brandIcon: AgentBrandIcon? { icon.flatMap { AgentBrandIcon(rawValue: $0) } }
}

struct RestartedSession: Decodable, Identifiable, Hashable, Sendable {
    var sessionId: String
    var cwd: String?
    var window: String?
    var team: String?
    var task: String?
    var title: String?
    var id: String { sessionId }
    var label: String { (title?.isEmpty == false ? title : nil) ?? sessionId }
}

struct SessionActivity: Decodable, Identifiable, Hashable, Sendable {
    struct Tool: Decodable, Hashable, Sendable { var name: String?; var detail: String? }

    var sessionId: String?
    var pid: Int?
    var pane: String?
    var cwd: String?
    var title: String?
    var prompt: String?
    var status: String?
    var since: Int64?
    var started: Int64?
    var tool: Tool?
    var text: String?
    var model: String?
    var context: Int64?
    var new: Bool?
    var shells: Int?
    var waiting: String?
    var waitingItem: String?
    var waitingOpen: Int?
    /// Why the terminal waits (status "waiting"), e.g. "input needed".
    var waitingFor: String?
    /// The to-do item in progress, or the latest progress note.
    var step: String?

    var id: String { (sessionId?.isEmpty == false ? sessionId! : "pid\(pid ?? 0)") }
    var label: String {
        if let t = title, !t.isEmpty { return t }
        if let p = prompt, !p.isEmpty { return p }
        return new == true ? "New session" : "Untitled session"
    }

    /// The step shown under the title, only while the session works or waits.
    var currentStep: String? {
        guard let s = step, !s.isEmpty, status == "busy" || status == "waiting" || (shells ?? 0) > 0 else { return nil }
        return s
    }

    /// Waits at the terminal without an inbox request (a question on its screen).
    var waitsOnScreen: Bool { status == "waiting" && (waitingItem ?? "").isEmpty }

    enum State: String { case waiting, working, background, new, idle, sleeping }

    /// As the web UI's Agents page decides it.
    var state: State {
        if let w = waiting, !w.isEmpty, w != "idle" || (waitingOpen ?? 0) > 0 { return .waiting }
        if status == "waiting" { return .waiting }
        if status == "busy" { return .working }
        if (shells ?? 0) > 0 { return .background }
        if new == true { return .new }
        if let s = since, Date().timeIntervalSince1970 - TimeInterval(s) > 600 { return .sleeping }
        return .idle
    }
}

struct Run: Decodable, Identifiable, Hashable, Sendable {
    var id: String
    var title: String
    var status: String
    var step: String?
    var percent: Double?
    var message: String?
    var updated: Date?
}

// MARK: - /api/chat

struct ChatResponse: Decodable, Sendable {
    var cursor: Int64
    var entries: [ChatEntry]
    var reset: Bool?
    var more: Bool?
}

struct ChatEntry: Decodable, Identifiable, Hashable, Sendable {
    struct Usage: Decodable, Hashable, Sendable { var `in`: Int64?; var out: Int64? }
    /// A picture in the conversation: a tool's screenshot or one you pasted,
    /// fetched with `GET /api/chat/image?ref=`.
    struct Picture: Decodable, Hashable, Sendable { var ref: String; var type: String?; var bytes: Int64? }
    /// The page a browser tool's result shows.
    struct Page: Decodable, Hashable, Sendable { var url: String?; var title: String? }

    var id: String
    var kind: String // user | marker | text | tool | result
    var ts: String?
    var text: String?
    var name: String?
    var title: String?
    var detail: String?
    var tool: String?
    var error: Bool?
    var lines: Int?
    var model: String?
    var usage: Usage?
    var images: [Picture]?
    var page: Page?
    /// A message you typed while the agent worked, read within the running turn.
    var midTurn: Bool?
    /// A `/name` command that started a skill.
    var skill: Bool?
}

// MARK: - /api/sessions

struct SessionsResponse: Decodable, Sendable {
    struct Worker: Decodable, Sendable { var connected: Bool?; var mode: String? }
    struct Report: Decodable, Sendable { var errors: [String: String]?; var sessions: [StoredSession]? }
    var worker: Worker?
    var report: Report?
}

struct StoredSession: Decodable, Identifiable, Hashable, Sendable {
    struct Usage: Decodable, Hashable, Sendable {
        var input: Int64?; var output: Int64?; var cacheWrite: Int64?; var cacheRead: Int64?; var messages: Int64?
    }
    struct Live: Decodable, Hashable, Sendable { var pid: Int?; var status: String?; var tmux: String? }

    var agent: String
    var id: String
    var cwd: String?
    var gitBranch: String?
    var title: String?
    var firstPrompt: String?
    var prompts: Int?
    var started: Int64?
    var lastActivity: Int64?
    var size: Int64?
    var pending: Bool?
    var model: String?
    var context: Int64?
    var usage: Usage?
    var live: Live?

    var key: String { id.isEmpty ? "\(agent)/pid\(live?.pid ?? 0)" : "\(agent)/\(id)" }
    var label: String {
        if pending == true { return "New session (no prompt yet)" }
        if let t = title, !t.isEmpty { return t }
        return firstPrompt ?? "Session"
    }
}

// MARK: - /api/containers

struct ContainersResponse: Decodable, Sendable {
    struct Worker: Decodable, Sendable { var connected: Bool?; var mode: String? }
    struct JobRow: Decodable, Sendable { var job: HostJob }
    var worker: Worker?
    var report: HostReport?
    var jobs: [JobRow]?
}

struct HostReport: Decodable, Sendable {
    /// The agents' command-line tool: installed, latest and configured version.
    struct AgentCLI: Decodable, Sendable { var installed: String?; var latest: String?; var configured: String? }
    var host: String?
    var error: String?
    var checking: Bool?
    var checkedAt: Date?
    var cli: AgentCLI?
    var services: [Service]?

    enum CodingKeys: String, CodingKey {
        case host, error, checking, checkedAt, services
        case cli = "claude"
    }
}

struct HostBadge: Decodable, Hashable, Sendable {
    var tone: String? // ok | warn | err | dim
    var icon: String?
    var word: String?
}

struct Service: Decodable, Identifiable, Hashable, Sendable {
    var name: String
    var image: String?
    var agent: Bool?
    var buildable: Bool?
    var orphan: Bool?
    var running: Bool?
    var status: String?
    var state: HostBadge?
    var imageState: HostBadge?
    var config: HostBadge?
    var notes: [String]?
    var checkError: String?

    var id: String { name }
    var needsUpdate: Bool {
        ["Update available", "Old image: recreate", "Not built", "Not pulled"].contains(imageState?.word ?? "")
    }
}

struct HostJob: Decodable, Identifiable, Hashable, Sendable {
    var id: String
    var action: String
    var service: String?
    var session: String?
    var title: String
    var state: String // queued | running | done | failed
    var labels: [String]?
    var step: Int?
    var error: String?
    var created: Date?

    var finished: Bool { state == "done" || state == "failed" }
}

struct JobOutput: Decodable, Sendable {
    var job: HostJob
    var lines: [String]
    var total: Int
}

// MARK: - /api/mcp

struct MCPResponse: Decodable, Sendable {
    struct Config: Decodable, Sendable { var hash: String?; var error: String?; var servers: [MCPServer]? }
    var config: Config?
    var worker: Bool?
    var olderRelays: [String]?
    var agents: [MCPAgentReport]?
}

/// A stack MCP server as config/mcp-servers.json holds it. Kept as JSON so a
/// save writes back exactly what was read, with only `enabled` changed.
struct MCPServer: Codable, Identifiable, Hashable, Sendable {
    var raw: JSONValue
    init(from decoder: Decoder) throws { raw = try JSONValue(from: decoder) }
    func encode(to encoder: Encoder) throws { try raw.encode(to: encoder) }

    var id: String { name }
    var name: String { raw["name"]?.string ?? "" }
    var description: String? { raw["description"]?.string }
    var enabled: Bool { raw["enabled"]?.bool ?? true }
    var target: String {
        let c = raw["config"]
        if let u = c?["url"]?.string { return u }
        return ([c?["command"]?.string ?? ""] + (c?["args"]?.strings ?? [])).joined(separator: " ")
    }
    func with(enabled: Bool) -> MCPServer {
        var s = self
        s.raw.set(.bool(enabled), at: "/enabled")
        return s
    }
}

struct MCPAgentReport: Decodable, Identifiable, Hashable, Sendable {
    struct Server: Decodable, Hashable, Sendable {
        var name: String
        var target: String?
        var transport: String?
        var status: String?
        var detail: String?
        var source: String?
    }
    var agent: String
    var checkedAt: Int64?
    var managed: Bool?
    var syncError: String?
    var error: String?
    var servers: [Server]?
    var id: String { agent }
}

// MARK: - /api/usage

struct UsageResponse: Decodable, Sendable {
    struct Limit: Decodable, Hashable, Sendable { var utilization: Double?; var resets_at: String? }
    struct Agent: Decodable, Identifiable, Hashable, Sendable {
        var agent: String
        var identity: [String: String]?
        var plan: [String: String]?
        var limits: [String: Limit]?
        var limitsError: String?
        var connected: Bool?
        var id: String { agent }
    }
    struct Daily: Decodable, Hashable, Sendable {
        var d: Int
        var agent: String
        var model: String
        var `in`: Double
        var out: Double
        var cw5: Double
        var cw1: Double
        var cr: Double
        var n: Double
        var cost: Double
        var input: Double { `in` + cw5 + cw1 + cr }
    }
    struct Session: Decodable, Identifiable, Hashable, Sendable {
        var agent: String
        var id: String
        var title: String?
        var cwd: String?
        var model: String?
        var last: Int64?
        var days: [[Double]]? // [d, cost, out, input, cr, n]
    }
    var days: [String]
    var pricesAsOf: String?
    var agents: [Agent]?
    var daily: [Daily]?
    var sessions: [Session]?
}

// MARK: - /api/me

struct MeResponse: Decodable, Sendable {
    var user: String?
    var admin: Bool?
}

// MARK: - /api/ports

/// A port of an agent forwarded on the stack's host: `port` in the agent, `host` on the host.
struct AgentPort: Decodable, Hashable, Sendable {
    var port: Int
    var host: Int
}

struct PortsResponse: Decodable, Sendable {
    var agents: [String: [AgentPort]]?
}

// MARK: - /api/transcribe

/// Where the stack lets you dictate: `web` in the web UI (whisper runs on the
/// stack), `app` in this app (on the phone, `SPEECH_TO_TEXT_APP`). Older
/// stacks send only `on`, the web UI's.
struct SpeechInfo: Decodable, Sendable {
    var on: Bool?
    var web: Bool?
    var app: Bool?
}
