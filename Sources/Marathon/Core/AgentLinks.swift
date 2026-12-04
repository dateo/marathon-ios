import Foundation

/// Links to the agents' own ports (lib/agentlinks.js): every agent has a few
/// ports (3000 … 3004 by default) that the broker forwards on the stack's host,
/// behind its sign-in. An address the agent prints (`http://localhost:3000/x`,
/// `http://agent-2:3000`) opens as `<stack host>:<forwarded port>/x`.
enum AgentLinks {
    private static let local: Set<String> = ["localhost", "127.0.0.1", "0.0.0.0", "::1"]

    /// The forwarded port on the stack's host, with the broker's scheme and host.
    static func url(base: URL, hostPort: Int, path: String = "/", query: String? = nil, fragment: String? = nil) -> URL? {
        guard var c = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return nil }
        c.port = hostPort
        c.percentEncodedPath = path.isEmpty ? "/" : path
        c.percentEncodedQuery = query
        c.percentEncodedFragment = fragment
        return c.url
    }

    /// The address of an agent's local URL as the phone can reach it, or nil
    /// to leave the URL alone (not the agent's, or the port is not forwarded).
    static func rewrite(_ url: URL, agent: String, ports: [AgentPort], base: URL) -> URL? {
        guard !ports.isEmpty, let scheme = url.scheme, scheme == "http" || scheme == "https",
              let host = url.host, local.contains(host) || host == agent else { return nil }
        let port = url.port ?? (scheme == "https" ? 443 : 80)
        guard let hit = ports.first(where: { $0.port == port }),
              let c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        return Self.url(base: base, hostPort: hit.host, path: c.percentEncodedPath, query: c.percentEncodedQuery,
                        fragment: c.percentEncodedFragment)
    }
}
