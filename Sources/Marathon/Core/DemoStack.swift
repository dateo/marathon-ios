import Foundation

/// The built-in demo: a small marathon stack on the phone, with sample agents,
/// requests, conversations, sessions, usage, teams and channels, answering
/// the same UI API the broker does. Nothing leaves the phone. It lets someone
/// without a stack (and App Review) try every page; answering a request
/// removes it, writing to a session gets a reply.
actor DemoStack {
    static let shared = DemoStack()

    private var version: Int64 = 1
    private var inbox: [JSONValue] = []
    private var agents: [JSONValue] = []
    private var transcripts: [String: [JSONValue]] = [:]
    private var titles: [String: String] = [:]
    private var localModel = "qwen3-coder-30b"
    private let started = Date()

    /// Built on the first request (an actor's initializer cannot call its methods).
    private var built = false

    private init() {}

    /// Back to the first state (on sign-out).
    func reset() {
        version = 1
        titles = [:]
        localModel = "qwen3-coder-30b"
        built = false
    }

    // MARK: Answers

    func answer(_ method: String, _ path: String, query: [String: String], body: Data?) async throws -> Data {
        if !built { build(); built = true }
        let input = body.flatMap { try? JSONDecoder().decode(JSONValue.self, from: $0) } ?? .null
        switch (method, path) {
        case ("GET", "/api/session"): return Data()
        case ("GET", "/api/node"):
            return json(["node": "demo", "address": "demo", "sso": false, "ssoApp": false, "tokenSignIn": true])
        case ("GET", "/api/inbox"):
            if let since = query["since"].flatMap(Int64.init), since == version {
                // A long poll: nothing changes in the demo unless you act.
                try? await Task.sleep(for: .seconds(min(Double(query["wait"] ?? "25") ?? 25, 25)))
            }
            return json(["version": .number(Double(version)), "items": .array(inbox)])
        case ("POST", "/api/action"):
            return json(act(input["action"] ?? .null))
        case ("GET", "/api/activity"):
            return json(["agents": .array(agents), "now": .string(iso(0))])
        case ("GET", "/api/chat"):
            let key = (query["agent"] ?? "") + "/" + (query["session"] ?? "")
            let all = transcripts[key] ?? []
            let from = min(Int(query["cursor"] ?? "0") ?? 0, all.count)
            return json(["cursor": .number(Double(all.count)), "entries": .array(Array(all[from...])), "more": false])
        case ("POST", "/api/chat/send"):
            send(agent: input["agent"]?.string ?? "", session: input["session"]?.string ?? "", text: input["text"]?.string ?? "")
            return json(["ok": true, "how": "sent", "pane": "%1"])
        case ("POST", "/api/chat/interrupt"), ("POST", "/api/restarted/dismiss"):
            if path.hasSuffix("dismiss") { dropRestarted(input) }
            return json(["ok": true])
        case ("POST", "/api/restarted/resume"):
            dropRestarted(input)
            return json(["ok": true, "pane": "%7"])
        case ("POST", "/api/session/rename"):
            let key = (input["agent"]?.string ?? "") + "/" + (input["session"]?.string ?? "")
            titles[key] = input["name"]?.string ?? ""
            applyTitles()
            return json(["ok": true])
        case ("GET", "/api/sessions"): return json(sessionsReport())
        case ("GET", "/api/transcribe"): return json(["on": false, "web": false, "app": true])
        case ("GET", "/api/usage"): return json(usage())
        case ("GET", "/api/mcp"): return json(mcp())
        case ("POST", "/api/mcp/check"): return json(["asked": ["agent-1", "agent-2"]])
        case ("POST", "/api/mcp/remove"): return json(["ok": true])
        case ("POST", "/api/mcp/save"), ("POST", "/api/containers/action"):
            return json(job(input["action"]?.string ?? "mcp_save", service: input["service"]?.string ?? ""))
        case ("GET", "/api/containers"): return json(containers())
        case ("GET", "/api/containers/job"):
            let id = query["id"] ?? "demo-job"
            let lines: [JSONValue] = ["Checking the images…", "Every service is up to date.", "This is the demo: nothing was changed."]
            return json(["job": job("check", service: "", id: id), "from": 0, "lines": .array(lines), "total": 3])
        case ("GET", "/api/new-session"): return json(newSession(query["agent"]))
        case ("GET", "/api/phei/teams"): return json(teams())
        case ("POST", "/api/phei/teams"), ("PATCH", _), ("DELETE", _):
            return json(["ok": true])
        case ("GET", "/api/phei/channels"): return json(channels())
        case ("GET", "/api/llm/models"):
            return json(["configured": true, "stale": false, "model": .string(localModel), "models": [
                ["id": "qwen3-coder-30b", "maxModelLen": 131072], ["id": "devstral-small", "maxModelLen": 65536]]])
        case ("PUT", "/api/llm/model"):
            localModel = input["model"]?.string ?? localModel
            return Data()
        case ("GET", "/api/me"): return json(["user": "", "admin": false])
        case ("GET", "/api/ports"): return json(["agents": [:]])
        case ("GET", "/api/artifacts"):
            return json(["artifacts": [], "agents": [["agent": "agent-1", "account": "demo@example.com", "ready": true]]])
        case ("POST", "/api/artifacts/import"): return json(["ok": true, "agent": "agent-1", "pane": "%9"])
        case ("POST", "/api/chat/upload"):
            let name = input["name"]?.string ?? "file"
            return json(["path": .string("/home/developer/chat-uploads/demo/\(name)"), "name": .string(name), "bytes": .number(0)])
        case ("GET", "/api/file"):
            let path = query["path"] ?? ""
            return Data("This is the demo: the file viewer shows \(path) from the agent here.\n".utf8)
        case ("GET", "/api/push/status"): return json(["enabled": false, "devices": []])
        case ("POST", "/api/push/test"): return json(["results": []])
        case ("POST", _) where path.hasPrefix("/api/push/") || path.hasPrefix("/api/phei/teams/"):
            return json(["ok": true])
        default:
            throw BrokerError.http(404, "The demo has no \(path). Sign out and connect your stack to use it.")
        }
    }

    // MARK: Changes

    private func act(_ action: JSONValue) -> JSONValue {
        let surface = action["surfaceId"]?.string ?? ""
        if surface == "new-session" {
            let agent = action["context"]?["agent"]?.strings.first ?? "agent-1"
            return ["ok": true, "agent": .string(agent), "pane": "%5"]
        }
        guard let i = inbox.firstIndex(where: { $0["id"]?.string == surface }) else {
            return ["ok": true]
        }
        let item = inbox.remove(at: i)
        version += 1
        // The session that waited goes back to work.
        let session = item["sessionId"]?.string ?? ""
        agents = agents.map { a in
            var a = a
            let sessions = (a["sessions"]?.array ?? []).map { s -> JSONValue in
                guard s["sessionId"]?.string == session else { return s }
                var s = s
                for key in ["waiting", "waitingItem", "waitingFor"] { s.set(.string(""), at: "/\(key)") }
                s.set(0, at: "/waitingOpen")
                s.set("busy", at: "/status")
                s.set(.number(now(-1)), at: "/since")
                return s
            }
            a.set(.array(sessions), at: "/sessions")
            return a
        }
        let agent = item["agent"]?.string ?? ""
        let name = (action["name"]?.string ?? "").split(separator: ".").last.map(String.init) ?? ""
        let reply = ["allow": "Allowed. Running it now.", "deny": "Denied. I will find another way.",
                     "answer": "Thanks, going on with that.", "reply": "Got it, continuing."][name] ?? "Continuing."
        transcripts[agent + "/" + session, default: []].append(entry("text", ["text": .string(reply), "model": "demo"]))
        return ["ok": true, "status": "sending"]
    }

    private func send(agent: String, session: String, text: String) {
        let key = agent + "/" + session
        transcripts[key, default: []].append(entry("user", ["text": .string(text)]))
        transcripts[key, default: []].append(entry("text", [
            "text": .string("This is the demo, so nothing runs here. On your stack the agent would now work on:\n\n> \(text)"),
            "model": "demo", "usage": ["in": 1200, "out": 40]]))
    }

    private func dropRestarted(_ input: JSONValue) {
        let agent = input["agent"]?.string, session = input["session"]?.string
        agents = agents.map { a in
            guard a["agent"]?.string == agent else { return a }
            var a = a
            a.set(.array((a["restarted"]?.array ?? []).filter { $0["sessionId"]?.string != session }), at: "/restarted")
            return a
        }
    }

    private func applyTitles() {
        agents = agents.map { a in
            var a = a
            let name = a["agent"]?.string ?? ""
            let sessions = (a["sessions"]?.array ?? []).map { s -> JSONValue in
                guard let t = titles[name + "/" + (s["sessionId"]?.string ?? "")] else { return s }
                var s = s
                s.set(.string(t.isEmpty ? (s["prompt"]?.string ?? "") : t), at: "/title")
                return s
            }
            a.set(.array(sessions), at: "/sessions")
            return a
        }
    }

    // MARK: Sample data

    private static let s1 = "8c1f0e2a-4b7d-4c1e-9a52-1d2f3e4a5b61"
    private static let s2 = "2b6e9f10-3c4d-4e5f-8a7b-6c5d4e3f2a12"
    private static let s3 = "5d4c3b2a-1f0e-4d9c-8b7a-6f5e4d3c2b13"
    private static let s4 = "9a8b7c6d-5e4f-4a3b-9c2d-1e0f9a8b7c14"
    private static let s5 = "0f1e2d3c-4b5a-4f6e-8d7c-9b0a1f2e3d15"
    private static let s6 = "7e6d5c4b-3a2f-4e1d-9c0b-8a7f6e5d4c16"

    private func now(_ offset: Double) -> Double { (Date().timeIntervalSince1970 + offset).rounded() }
    private func iso(_ offset: Double) -> String {
        let f = ISO8601DateFormatter()
        return f.string(from: Date().addingTimeInterval(offset))
    }
    private func json(_ v: JSONValue) -> Data { (try? JSONEncoder().encode(v)) ?? Data() }

    private func build() {
        let a1 = "agent-1", a2 = "agent-2", a3 = "agent-3"
        agents = [
            ["agent": .string(a1), "identity": ["email": "you@example.com"], "connected": true,
             "features": ["interrupt", "mcp", "dialog", "team", "restarted", "spawn", "rename"],
             "sessions": [
                session(Self.s1, pane: "%1", cwd: "/home/developer/src/shop", prompt: "Add a checkout page to the shop",
                        status: "waiting", since: -40, waiting: "question", item: "demo-question",
                        step: "Choosing the database for orders"),
                session(Self.s2, pane: "%2", cwd: "/home/developer/src/shop", prompt: "Upgrade the payment library",
                        status: "waiting", since: -70, waiting: "permission", item: "demo-permission",
                        tool: ("Bash", "npm install stripe@15")),
             ],
             "runs": [["id": "run-1", "title": "Nightly dependency check", "status": "active", "step": "3/5",
                       "percent": 60, "message": "Two of five packages have updates.", "updated": .string(iso(-120))]]],
            ["agent": .string(a2), "identity": ["email": "you@example.com"], "connected": true,
             "features": ["interrupt", "mcp", "dialog", "team", "restarted", "spawn", "rename"],
             "sessions": [
                session(Self.s3, pane: "%1", cwd: "/home/developer/src/docs", prompt: "Write the release notes for 2.4",
                        status: "idle", since: -300, waiting: "idle", item: "demo-idle", open: 2),
                session(Self.s4, pane: "%2", cwd: "/home/developer/src/search", prompt: "Refactor the search index",
                        status: "busy", since: -5, tool: ("Edit", "src/index/builder.ts"),
                        step: "Splitting the builder into stages"),
             ],
             "restarted": [["sessionId": .string(Self.s5), "cwd": "/home/developer/src/api", "window": "3", "team": "",
                            "title": "Migrate the API to v2"]]],
            ["agent": .string(a3), "identity": [:], "connected": true, "local": true, "model": .string(localModel),
             "features": ["interrupt", "mcp", "rename"],
             "sessions": [
                session(Self.s6, pane: "%1", cwd: "/home/developer/src/help", prompt: "Translate the help pages",
                        status: "idle", since: -20, shells: 1, step: "Waiting for the site build"),
             ]],
        ]
        inbox = [
            item("demo-permission", kind: "permission", agent: a1, session: Self.s2, cwd: "/home/developer/src/shop",
                 summary: "Bash: npm install stripe@15", created: -70, a2ui: permissionSurface("demo-permission")),
            item("demo-question", kind: "question", agent: a1, session: Self.s1, cwd: "/home/developer/src/shop",
                 summary: "Which database should the orders use?", created: -40, a2ui: questionSurface("demo-question")),
            item("demo-idle", kind: "idle", agent: a2, session: Self.s3, cwd: "/home/developer/src/docs",
                 summary: "Release notes for 2.4 drafted; 2 open points", created: -300, a2ui: idleSurface("demo-idle"),
                 open: ["Mention the new export format? [yes | no]", "Which date should the release carry?"]),
        ]
        transcripts = [
            "\(a1)/\(Self.s1)": [
                entry("user", ["text": "Add a checkout page to the shop: cart summary, address, payment."]),
                entry("text", ["text": "I'll add the page in three steps: the cart summary, the address form, then the payment step.", "model": "demo", "usage": ["in": 18000, "out": 120]]),
                entry("tool", ["name": "Read", "title": "Read src/cart/summary.tsx", "detail": "{\"file\":\"src/cart/summary.tsx\"}"], id: "t1"),
                entry("result", ["tool": "t1", "text": "export function CartSummary() { … }", "lines": 48]),
                entry("tool", ["name": "Edit", "title": "Edited src/pages/checkout.tsx", "detail": "{\"file\":\"src/pages/checkout.tsx\"}"], id: "t2"),
                entry("result", ["tool": "t2", "text": "+86 −0", "lines": 1]),
                entry("text", ["text": "The page and the cart summary are in place. Orders need a table now, so I asked you which database to use.\n\n| Step | State |\n|---|---|\n| Cart summary | done |\n| Address form | done |\n| Payment | waits for the database |\n\n```mermaid\nflowchart LR\n  Cart[Cart summary] --> Address[Address form]\n  Address --> Pay{Payment}\n  Pay -->|database chosen| Orders[(Orders)]\n```", "model": "demo", "usage": ["in": 21000, "out": 210]]),
            ],
            "\(a2)/\(Self.s3)": [
                entry("user", ["text": "Write the release notes for 2.4 from the merged pull requests."]),
                entry("tool", ["name": "Bash", "title": "Listed the merged pull requests", "detail": "{\"command\":\"git log --merges v2.3..main\"}"], id: "t3"),
                entry("result", ["tool": "t3", "text": "14 merges", "lines": 14]),
                entry("text", ["text": "The release notes are in `docs/releases/2.4.md`: new export format, faster search, eleven fixes.\n\nStill open:\n- Mention the new export format? [yes | no]\n- Which date should the release carry?", "model": "demo", "usage": ["in": 9000, "out": 340]]),
            ],
        ]
        applyTitles()
    }

    private func session(_ id: String, pane: String, cwd: String, prompt: String, status: String, since: Double,
                         waiting: String = "", item: String = "", open: Int = 0, shells: Int = 0,
                         tool: (String, String)? = nil, step: String = "") -> JSONValue {
        var s: JSONValue = [
            "sessionId": .string(id), "pid": 4100, "pane": .string(pane), "window": "1", "cwd": .string(cwd),
            "title": .string(prompt), "prompt": .string(prompt), "status": .string(status),
            "since": .number(now(since)), "started": .number(now(-5400)), "model": "demo-model",
            "context": 64000, "shells": .number(Double(shells)), "step": .string(step),
            "waiting": .string(waiting), "waitingItem": .string(item), "waitingOpen": .number(Double(open)),
        ]
        if let tool { s.set(["name": .string(tool.0), "detail": .string(tool.1)], at: "/tool") }
        if status == "waiting", waiting.isEmpty { s.set("input needed", at: "/waitingFor") }
        return s
    }

    private func item(_ id: String, kind: String, agent: String, session: String, cwd: String, summary: String,
                      created: Double, a2ui: JSONValue, open: [String] = []) -> JSONValue {
        ["id": .string(id), "kind": .string(kind), "agent": .string(agent), "sessionId": .string(session),
         "cwd": .string(cwd), "created": .string(iso(created)), "summary": .string(summary), "status": "pending",
         "openItems": .array(open.map { .string($0) }), "a2ui": a2ui]
    }

    private func entry(_ kind: String, _ fields: [String: JSONValue], id: String? = nil) -> JSONValue {
        var e: [String: JSONValue] = ["id": .string(id ?? UUID().uuidString), "kind": .string(kind), "ts": .string(iso(-60))]
        for (k, v) in fields { e[k] = v }
        return .object(e)
    }

    // MARK: A2UI surfaces, shaped as the broker builds them (broker/a2ui.go)

    private func text(_ id: String, _ s: String, caption: Bool = false) -> JSONValue {
        var t: JSONValue = ["id": .string(id), "component": "Text", "text": .string(s)]
        if caption { t.set("caption", at: "/variant") }
        return t
    }

    private func button(_ id: String, _ label: String, _ event: String, primary: Bool = false,
                        context: JSONValue = [:]) -> [JSONValue] {
        var b: JSONValue = ["id": .string(id), "component": "Button", "child": .string(id + "_label"),
                            "action": ["event": ["name": .string(event), "context": context]]]
        if primary { b.set("primary", at: "/variant") }
        return [text(id + "_label", label), b]
    }

    private func surface(_ id: String, _ children: [JSONValue], buttons: [[JSONValue]], data: JSONValue) -> JSONValue {
        let buttonComponents = buttons.flatMap { $0 }
        let buttonIds = buttons.compactMap { $0.last?["id"] }
        let comps = children + buttonComponents + [
            ["id": "buttons", "component": "Row", "children": .array(buttonIds)],
            ["id": "content", "component": "Column", "children": .array(children.compactMap { $0["id"] } + ["buttons"])],
            ["id": "root", "component": "Card", "child": "content"],
        ]
        return [["version": "1.0", "createSurface": ["surfaceId": .string(id), "catalogId": "https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json",
                                                    "components": .array(comps), "dataModel": data]]]
    }

    private func permissionSurface(_ id: String) -> JSONValue {
        surface(id, [
            text("title", "**agent-1** asks for permission"),
            text("where", "/home/developer/src/shop", caption: true),
            text("summary", "**Bash: npm install stripe@15**"),
            text("detail", "```\nnpm install stripe@15\n```"),
            ["id": "reason", "component": "TextField", "label": "Reason (sent to the agent when you deny)",
             "value": ["@path": "/reason"], "placeholder": "Why not, or what to do instead…"],
        ], buttons: [
            button("allow", "Allow", "permission.allow", primary: true),
            button("deny", "Deny", "permission.deny", context: ["reason": ["@path": "/reason"]]),
        ], data: ["reason": ""])
    }

    private func questionSurface(_ id: String) -> JSONValue {
        surface(id, [
            text("title", "**agent-1** asks"),
            text("where", "/home/developer/src/shop", caption: true),
            ["id": "q0", "component": "ChoicePicker", "label": "Which database should the orders use?",
             "variant": "mutuallyExclusive", "value": ["@path": "/answers/0"],
             "options": [["label": "PostgreSQL · the shop's existing database", "value": "PostgreSQL"],
                         ["label": "SQLite · a file next to the app", "value": "SQLite"]]],
            ["id": "other0", "component": "TextField", "label": "Other answer (optional)",
             "value": ["@path": "/other/0"], "placeholder": "Your own answer…"],
        ], buttons: [
            button("answer", "Send answer", "question.answer", primary: true,
                   context: ["answers": ["@path": "/answers"], "other": ["@path": "/other"]]),
            button("release", "Answer in the terminal", "question.release"),
        ], data: ["answers": [[]], "other": [""]])
    }

    private func idleSurface(_ id: String) -> JSONValue {
        surface(id, [
            text("title", "**agent-2** finished; 2 open points for you. Answer them below, add a next prompt if you like."),
            text("where", "/home/developer/src/docs", caption: true),
            text("message", "The release notes are in `docs/releases/2.4.md`: new export format, faster search, eleven fixes."),
            text("open_title", "**Still open**"),
            text("q0", "**1.** Mention the new export format?"),
            ["id": "choice0", "component": "ChoicePicker", "label": "Answer to point 1", "variant": "mutuallyExclusive",
             "displayStyle": "chips", "options": [["label": "yes", "value": "yes"], ["label": "no", "value": "no"]],
             "value": ["@path": "/choice/0"]],
            ["id": "open0", "component": "TextField", "label": "Comment (optional)", "value": ["@path": "/open/0"],
             "placeholder": "Anything the options do not cover…"],
            text("q1", "**2.** Which date should the release carry?"),
            ["id": "open1", "component": "TextField", "label": "Your answer", "value": ["@path": "/open/1"],
             "placeholder": "Leave empty to skip…"],
            ["id": "prompt", "component": "TextField", "label": "Next prompt", "variant": "longText",
             "value": ["@path": "/prompt"], "placeholder": "Continue with…"],
        ], buttons: [
            button("reply", "Send to the agent", "idle.reply", primary: true,
                   context: ["open": ["@path": "/open"], "choice": ["@path": "/choice"], "prompt": ["@path": "/prompt"]]),
            // The session's suggested next prompt, sent as it is (broker/suggestion.go).
            button("suggested", "Send: \"Publish the notes on the website\"", "idle.reply",
                   context: ["open": ["@path": "/open"], "choice": ["@path": "/choice"], "prompt": "Publish the notes on the website"]),
            button("dismiss", "Dismiss", "idle.dismiss"),
        ], data: ["open": ["", ""], "choice": [[], []], "prompt": ""])
    }

    private func newSession(_ chosen: String?) -> JSONValue {
        let agent = chosen ?? "agent-1"
        let form = surface("new-session", [
            text("about", "Starts a session in a new window of the agent's tmux. This is the demo: nothing starts.", caption: true),
            ["id": "agent", "component": "ChoicePicker", "label": "Agent", "variant": "mutuallyExclusive",
             "options": [["label": "agent-1", "value": "agent-1"], ["label": "agent-2", "value": "agent-2"],
                         ["label": "agent-3", "value": "agent-3"]], "value": ["@path": "/agent"]],
            ["id": "folder", "component": "TextField", "label": "Folder (optional, default: the agent's working folder)",
             "value": ["@path": "/folder"]],
            ["id": "prompt", "component": "TextField", "label": "First prompt (optional)", "variant": "longText",
             "value": ["@path": "/prompt"]],
        ], buttons: [
            button("start", "Start session", "new_session.start", primary: true,
                   context: ["agent": ["@path": "/agent"], "folder": ["@path": "/folder"], "prompt": ["@path": "/prompt"]]),
        ], data: ["agent": [.string(agent)], "folder": "", "prompt": ""])
        return ["agents": ["agent-1", "agent-2", "agent-3"], "agent": .string(agent), "a2ui": form]
    }

    private func sessionsReport() -> JSONValue {
        var rows: [JSONValue] = []
        for a in agents {
            let name = a["agent"]?.string ?? ""
            for s in a["sessions"]?.array ?? [] {
                rows.append(["agent": .string(name), "id": s["sessionId"] ?? "", "cwd": s["cwd"] ?? "",
                             "gitBranch": "main", "title": s["title"] ?? "", "firstPrompt": s["prompt"] ?? "",
                             "prompts": 6, "started": .number(now(-5400)), "lastActivity": s["since"] ?? 0,
                             "size": 240000, "model": "demo-model", "context": 64000,
                             "usage": ["input": 420000, "output": 18000, "cacheWrite": 90000, "cacheRead": 2400000, "messages": 84],
                             "live": ["pid": 4100, "status": s["status"] ?? "idle", "tmux": "code:1.0"]])
            }
        }
        rows.append(["agent": "agent-2", "id": .string(Self.s5), "cwd": "/home/developer/src/api", "gitBranch": "api-v2",
                     "title": "Migrate the API to v2", "firstPrompt": "Migrate the API to v2", "prompts": 14,
                     "started": .number(now(-86400 * 2)), "lastActivity": .number(now(-86400)), "size": 900000,
                     "model": "demo-model", "context": 120000,
                     "usage": ["input": 1_200_000, "output": 64000, "cacheWrite": 300000, "cacheRead": 8_000_000, "messages": 210]])
        return ["worker": ["connected": true, "mode": "serve"], "report": ["sessions": .array(rows)]]
    }

    private func usage() -> JSONValue {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let days = (0..<35).map { f.string(from: Date().addingTimeInterval(Double($0 - 34) * 86400)) }
        var daily: [JSONValue] = []
        for d in 0..<35 {
            for (i, agent) in ["agent-1", "agent-2", "agent-3"].enumerated() {
                let base = Double((d * 37 + i * 53) % 90 + 20)
                let weekend = (d % 7 == 5 || d % 7 == 6) ? 0.25 : 1.0
                let cost = i == 2 ? 0 : (base / 10 * weekend).rounded() / 1
                daily.append(["d": .number(Double(d)), "agent": .string(agent), "model": i == 2 ? "local" : "demo-model",
                              "in": .number(base * 900 * weekend), "out": .number(base * 400 * weekend),
                              "cw5": .number(base * 300 * weekend), "cw1": 0, "cr": .number(base * 9000 * weekend),
                              "n": .number((base * weekend).rounded()), "cost": .number(cost)])
            }
        }
        let limits: JSONValue = ["five_hour": ["utilization": 42, "resets_at": .string(iso(7200))],
                                 "seven_day": ["utilization": 63, "resets_at": .string(iso(86400 * 3))]]
        return ["days": .array(days.map { .string($0) }), "pricesAsOf": "2026-11-01",
                "agents": [["agent": "agent-1", "identity": ["email": "you@example.com"], "plan": ["subscriptionType": "max"], "limits": limits],
                           ["agent": "agent-2", "identity": ["email": "you@example.com"], "plan": ["subscriptionType": "max"], "limits": limits]],
                "daily": .array(daily),
                "sessions": [["agent": "agent-1", "id": .string(Self.s1), "title": "Add a checkout page to the shop", "model": "demo-model",
                              "last": .number(now(0)), "days": [[34, 12.4, 18000, 510000, 2400000, 84], [33, 6.1, 9000, 260000, 1200000, 40]]],
                             ["agent": "agent-2", "id": .string(Self.s5), "title": "Migrate the API to v2", "model": "demo-model",
                              "last": .number(now(-86400)), "days": [[33, 21.7, 64000, 1500000, 8000000, 210]]]]]
    }

    private func mcp() -> JSONValue {
        let servers: JSONValue = [
            ["name": "github", "description": "Issues, pull requests and code on GitHub", "enabled": true,
             "config": ["type": "http", "url": "http://github-mcp:8080/mcp"]],
            ["name": "playwright", "description": "A browser the agents can drive", "enabled": true,
             "config": ["type": "http", "url": "http://playwright:8931/mcp"]],
            ["name": "sentry", "description": "Errors from Sentry", "enabled": false,
             "config": ["type": "http", "url": "http://sentry-mcp:8080/mcp"]],
        ]
        func report(_ agent: String, playwright: String) -> JSONValue {
            ["agent": .string(agent), "checkedAt": .number(now(-30)), "managed": true, "syncError": "", "error": "",
             "servers": [["name": "github", "status": "connected", "source": "stack", "transport": "http", "target": "http://github-mcp:8080/mcp"],
                         ["name": "playwright", "status": .string(playwright), "source": "stack", "transport": "http", "target": "http://playwright:8931/mcp"]]]
        }
        return ["config": ["hash": "demo", "servers": servers], "worker": true, "olderRelays": [],
                "agents": [report("agent-1", playwright: "connected"), report("agent-2", playwright: "needs_auth")]]
    }

    private func containers() -> JSONValue {
        func service(_ name: String, agent: Bool, image: (String, String) = ("ok", "Up to date")) -> JSONValue {
            ["name": .string(name), "agent": .bool(agent), "buildable": .bool(agent), "orphan": false, "running": true,
             "status": "Up 3 days", "state": ["tone": "ok", "word": "Running"],
             "imageState": ["tone": .string(image.0), "word": .string(image.1)], "config": ["tone": "ok", "word": "In sync"]]
        }
        return ["worker": ["connected": true, "mode": "serve"],
                "report": ["host": "demo-host", "checking": false, "checkedAt": .string(iso(-600)),
                           "services": [service("session-broker", agent: false), service("agent-1", agent: true),
                                        service("agent-2", agent: true, image: ("warn", "Update available")),
                                        service("agent-3", agent: true), service("phei", agent: false)]],
                "jobs": [["job": job("check", service: "", id: "demo-job"), "lines": 3]]]
    }

    private func job(_ action: String, service: String, id: String = "demo-job") -> JSONValue {
        ["id": .string(id), "action": .string(action), "service": .string(service), "title": "Check for updates (demo)",
         "state": "done", "step": 0, "created": .string(iso(-5))]
    }

    private func teams() -> JSONValue {
        [["team": ["id": "t_demo000000000001", "name": "shop", "agents": ["agent-1", "agent-2"], "leaderAgent": "agent-1",
                   "spawn": ["mode": "ask", "max": 3],
                   "members": [["sessionId": .string("cc-" + Self.s1), "agent": "agent-1", "role": "leader"],
                               ["sessionId": .string("cc-" + Self.s4), "agent": "agent-2", "role": "member"]]],
          "peers": [["sessionId": .string("cc-" + Self.s1), "agent": "agent-1", "info": ["state": "waits for you"], "run": ["title": "Checkout page"]],
                    ["sessionId": .string("cc-" + Self.s4), "agent": "agent-2", "info": ["state": "working"]]],
          "tasks": [["id": "k_demo000000000001", "title": "Speed up the product search", "status": "assigned",
                     "spawnAgent": "agent-2", "assignee": .string("cc-" + Self.s4)],
                    ["id": "k_demo000000000002", "title": "Review the payment flow", "status": "open"]]]]
    }

    private func channels() -> JSONValue {
        ["questionMode": "first-answer",
         "channels": [["name": "inbox", "capabilities": ["buttons": true, "freeText": true, "forms": true, "inbound": true, "secure": true]],
                      ["name": "matrix", "capabilities": ["buttons": true, "freeText": true, "threads": true, "inbound": true, "secure": true]]]]
    }
}
