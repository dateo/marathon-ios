import Foundation

/// Where the broker is and how the app signs in: the stack's inbox token
/// (`BROKER_TOKEN`) or an SSO session the broker issued to the app. Either is
/// sent as a Bearer token.
struct BrokerConfig: Codable, Equatable, Sendable {
    enum Method: String, Codable, Sendable { case token, sso, demo }

    var baseURL: URL
    var token: String
    var method: Method? = .token
    /// Who signed in through SSO, and until when the session lasts.
    var user: String? = nil
    var expires: Date? = nil

    var isSSO: Bool { method == .sso }
    /// The built-in demo: sample data on the phone, no stack (DemoStack).
    var isDemo: Bool { method == .demo }

    static let demo = BrokerConfig(baseURL: URL(string: "https://demo.invalid")!, token: "demo", method: .demo)

    /// Reads the sign-in link stackctl shows (`W`): `http://host:8791/#token=…`,
    /// or a plain address. The token is empty when the link has none.
    static func parse(link: String, token: String = "") -> BrokerConfig? {
        var s = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return nil }
        if !s.contains("://") { s = "http://" + s }
        guard var c = URLComponents(string: s), let host = c.host, !host.isEmpty,
              c.scheme == "http" || c.scheme == "https" else { return nil }
        var tok = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if let frag = c.fragment {
            for part in frag.split(separator: "&") where part.hasPrefix("token=") {
                tok = String(part.dropFirst("token=".count)).removingPercentEncoding ?? tok
            }
        }
        c.fragment = nil
        c.query = nil
        c.path = ""
        guard let url = c.url else { return nil }
        return BrokerConfig(baseURL: url, token: tok, method: .token)
    }
}

/// `GET /api/node`: which stack this is and how it lets you sign in. Public.
struct NodeInfo: Decodable, Sendable {
    var node: String?
    var address: String?
    var sso: Bool?
    var tokenSignIn: Bool?
    var ssoApp: Bool?

    var name: String { (node?.isEmpty == false ? node : address) ?? "the stack" }
}

enum BrokerError: LocalizedError, Equatable {
    case http(Int, String)
    case badResponse

    var errorDescription: String? {
        switch self {
        case .http(401, _): return "Your sign-in is no longer valid. Sign in again; nothing you sent was lost."
        case .http(403, let m) where m.isEmpty: return "This phone may not use the stack inbox. Add its address to BROKER_ALLOW on the stack."
        case .http(let code, let m): return m.isEmpty ? "The broker answered \(code)." : m
        case .badResponse: return "The stack sent an answer this app does not understand. Update the app or the stack, then try again."
        }
    }

    var isUnauthorized: Bool { if case .http(401, _) = self { return true }; return false }
}

/// A thin client for the broker's UI API (`/api/…`), see docs/developer/broker-api.md.
struct BrokerClient: Sendable {
    let config: BrokerConfig
    private let session: URLSession

    init(config: BrokerConfig) {
        self.config = config
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 75 // long polls wait up to 60 s
        c.waitsForConnectivity = false
        c.httpCookieStorage = nil
        c.httpShouldSetCookies = false
        session = URLSession(configuration: c)
    }

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let c = try dec.singleValueContainer()
            if let n = try? c.decode(Double.self) {
                return Date(timeIntervalSince1970: n > 1e12 ? n / 1000 : n)
            }
            let s = try c.decode(String.self)
            if let d = Self.parseDate(s) { return d }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "not a date: \(s)")
        }
        return d
    }()

    static func parseDate(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }

    func url(_ path: String, _ query: [String: String] = [:]) -> URL {
        var c = URLComponents(url: config.baseURL, resolvingAgainstBaseURL: false)!
        c.path = path
        if !query.isEmpty {
            c.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        return c.url!
    }

    private func request(_ method: String, _ path: String, _ query: [String: String], body: Data?) -> URLRequest {
        var r = URLRequest(url: url(path, query))
        r.httpMethod = method
        r.setValue("Bearer \(config.token)", forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            r.httpBody = body
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return r
    }

    func data(_ method: String, _ path: String, query: [String: String] = [:], body: Data? = nil) async throws -> Data {
        if config.isDemo { return try await DemoStack.shared.answer(method, path, query: query, body: body) }
        let (data, resp) = try await session.data(for: request(method, path, query, body: body))
        guard let http = resp as? HTTPURLResponse else { throw BrokerError.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            let msg = (try? JSONDecoder().decode([String: String].self, from: data))?["error"] ?? ""
            throw BrokerError.http(http.statusCode, msg)
        }
        return data
    }

    /// A GET whose headers matter too (the file viewer's type and grant).
    func dataWithHeaders(_ path: String, query: [String: String] = [:]) async throws -> (Data, HTTPURLResponse?) {
        if config.isDemo { return (try await DemoStack.shared.answer("GET", path, query: query, body: nil), nil) }
        let (data, resp) = try await session.data(for: request("GET", path, query, body: nil))
        guard let http = resp as? HTTPURLResponse else { throw BrokerError.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            let msg = (try? JSONDecoder().decode([String: String].self, from: data))?["error"] ?? ""
            throw BrokerError.http(http.statusCode, msg)
        }
        return (data, http)
    }

    func get<T: Decodable>(_ path: String, query: [String: String] = [:], as: T.Type = T.self) async throws -> T {
        let d = try await data("GET", path, query: query)
        do { return try Self.decoder.decode(T.self, from: d) } catch { throw BrokerError.badResponse }
    }

    @discardableResult
    func post<B: Encodable>(_ path: String, _ body: B) async throws -> JSONValue {
        let d = try await data("POST", path, body: try JSONEncoder().encode(body))
        if d.isEmpty { return .null }
        return (try? Self.decoder.decode(JSONValue.self, from: d)) ?? .null
    }

    @discardableResult
    func put<B: Encodable>(_ path: String, _ body: B) async throws -> JSONValue {
        let d = try await data("PUT", path, body: try JSONEncoder().encode(body))
        if d.isEmpty { return .null }
        return (try? Self.decoder.decode(JSONValue.self, from: d)) ?? .null
    }

    // MARK: Endpoints

    /// Which stack this is and how it lets you sign in (no sign-in needed).
    static func node(at baseURL: URL) async throws -> NodeInfo {
        let probe = BrokerClient(config: BrokerConfig(baseURL: baseURL, token: ""))
        return try await probe.get("/api/node")
    }

    func inbox(since: Int64 = 0, wait: Int = 0) async throws -> InboxResponse {
        var q: [String: String] = [:]
        if since > 0 { q["since"] = String(since); q["wait"] = String(wait) }
        return try await get("/api/inbox", query: q)
    }

    /// Sends an A2UI v1.0 action message, as a button on a surface does.
    @discardableResult
    func action(name: String, surfaceId: String, sourceComponentId: String, context: JSONValue) async throws -> JSONValue {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let body: JSONValue = [
            "version": "1.0",
            "action": [
                "name": .string(name),
                "surfaceId": .string(surfaceId),
                "sourceComponentId": .string(sourceComponentId),
                "timestamp": .string(f.string(from: Date())),
                "context": context,
            ],
        ]
        return try await post("/api/action", body)
    }
}
