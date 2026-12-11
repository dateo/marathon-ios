import Foundation
import Observation
import UserNotifications

import SwiftUI

/// The bottom navigation (Mobile 3.2): marathon's phone destinations, then More.
/// `more` shows the page last chosen in the More sheet, with More active in the bar.
enum Tab: Hashable { case agents, inbox, sessions, more }

/// The pages that live under More (Mobile 3.2), in the sidebar's order.
enum MorePage: String, CaseIterable, Identifiable {
    case usage, containers, mcp, teams, artifacts, channels, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .usage: return "Usage"
        case .containers: return "Containers"
        case .mcp: return "MCP servers"
        case .teams: return "Teams"
        case .artifacts: return "Artifacts"
        case .channels: return "Channels"
        case .settings: return "Settings"
        }
    }
    var icon: Lucide {
        switch self {
        case .usage: return .chartColumn
        case .containers: return .container
        case .mcp: return .plug
        case .teams: return .users
        case .artifacts: return .library
        case .channels: return .radioTower
        case .settings: return .settings
        }
    }
}

/// The colour scheme chosen under More: the system's, or always light or dark.
enum SchemeChoice: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// App-wide state: the broker connection, the live inbox, and where a tapped
/// notification should lead.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    private(set) var config: BrokerConfig?
    private(set) var client: BrokerClient?

    var items: [InboxItem] = []
    private(set) var inboxVersion: Int64 = 0
    var inboxError: String?
    private(set) var inboxLoaded = false
    /// When the inbox last loaded, for the offline line ("last updated 10:42").
    private(set) var inboxUpdated: Date?

    /// Requests that wait for you: the bottom navigation's count and the app badge.
    var attentionCount: Int { items.filter(\.needsYou).count }

    /// The colour scheme chosen under More, kept on this phone.
    var scheme: SchemeChoice = SchemeChoice(rawValue: UserDefaults.standard.string(forKey: "colourScheme") ?? "") ?? .system {
        didSet { UserDefaults.standard.set(scheme.rawValue, forKey: "colourScheme") }
    }

    var tab: Tab = .inbox
    /// The More sheet is open; it does not switch the tab.
    var showMore = false
    /// The page under More that the `more` tab shows.
    var morePage: MorePage = .usage
    /// Full-screen tasks open (a conversation, the terminal, a request), per tab: while
    /// the active tab shows one, the bottom navigation hides (Mobile 3.2).
    var fullScreenTasks: [Tab: Int] = [:]
    var showsBottomNavigation: Bool { (fullScreenTasks[tab] ?? 0) == 0 }
    /// The Inbox tab's navigation: a tapped notification opens its request.
    var inboxPath: [String] = []

    let push = PushManager()

    /// The agents' names and icons from `/api/activity` (`look`), for every
    /// AgentChip, and which agents run on the stack's own model server: those
    /// have only their conversation, no terminal.
    private(set) var looks: [String: AgentLook] = [:]
    private(set) var localAgents: Set<String> = []
    /// The agents' forwarded ports (`/api/ports`): port in the agent -> port on the stack's host.
    private(set) var ports: [String: [AgentPort]] = [:]
    /// Whether the stack takes this sign-in for an admin's (`/api/me`): the
    /// inbox token is, an SSO session from the app never is.
    private(set) var isAdmin = false

    /// Why the sign-in screen shows again (a session ended), and the address to offer.
    var signInReason: String?
    var lastAddress: String {
        get { UserDefaults.standard.string(forKey: "lastAddress") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "lastAddress") }
    }

    private init() {
        guard let c = Keychain.load() else { return }
        if let exp = c.expires, exp < Date() {
            lastAddress = c.baseURL.absoluteString
            signInReason = "Your single sign-on session ended. Sign in again to continue."
            Keychain.delete()
            return
        }
        use(c)
    }

    private func use(_ c: BrokerConfig) {
        config = c
        client = BrokerClient(config: c)
    }

    // MARK: Sign-in

    /// Checks the address and token against the broker, then keeps them.
    func signIn(_ c: BrokerConfig) async throws {
        let probe = BrokerClient(config: c)
        _ = try await probe.data("GET", "/api/session")
        Keychain.save(c)
        if !c.isDemo { lastAddress = c.baseURL.absoluteString }
        signInReason = nil
        use(c)
        items = []
        inboxVersion = 0
        inboxLoaded = false
        if !c.isDemo { await push.enable() }
    }

    /// The broker no longer accepts the token or session: back to sign-in,
    /// keeping the address. Push stays registered, so alerts keep arriving.
    func sessionEnded() {
        guard config != nil else { return }
        signInReason = config?.isSSO == true
            ? "Your single sign-on session ended. Sign in again to continue."
            : "The stack no longer accepts this token; it may have changed. Sign in again."
        Keychain.delete()
        config = nil
        client = nil
        items = []
        inboxVersion = 0
        inboxLoaded = false
        looks = [:]
        localAgents = []
        ports = [:]
        isAdmin = false
    }

    func signOut() async {
        if config?.isDemo != true { await push.unregister() }
        await DemoStack.shared.reset()
        Keychain.delete()
        config = nil
        client = nil
        items = []
        inboxVersion = 0
        inboxLoaded = false
        try? await UNUserNotificationCenter.current().setBadgeCount(0)
    }

    // MARK: Inbox

    /// Long-polls the inbox while the app is in the foreground (`/api/inbox?since=&wait=`).
    /// The inbox's long poll. As in the web UI, the broker counts as not answering
    /// only after 10 s of failed requests: a single failure (the phone waking up, a
    /// network change, a broker restart) retries at once, then every 2 s.
    func runInbox() async {
        var failingSince: Date?
        while !Task.isCancelled, let client {
            do {
                let r = try await client.inbox(since: inboxVersion, wait: 50)
                apply(r)
                inboxError = nil
                failingSince = nil
            } catch is CancellationError {
                return
            } catch let e as URLError where e.code == .cancelled {
                return
            } catch {
                if (error as? BrokerError)?.isUnauthorized == true { sessionEnded(); return }
                let first = failingSince == nil
                let since = failingSince ?? Date()
                failingSince = since
                if Date().timeIntervalSince(since) >= 10 { inboxError = error.localizedDescription }
                if !first { try? await Task.sleep(for: .seconds(2)) }
            }
        }
    }

    func refreshInbox() async {
        guard let client else { return }
        do {
            apply(try await client.inbox())
            inboxError = nil
        } catch {
            if (error as? BrokerError)?.isUnauthorized == true { sessionEnded(); return }
            inboxError = error.localizedDescription
        }
    }

    private func apply(_ r: InboxResponse) {
        inboxVersion = r.version
        items = r.items.sorted { $0.created > $1.created }
        inboxLoaded = true
        inboxUpdated = Date()
        Task { await syncNotifications() }
    }

    func item(_ id: String) -> InboxItem? { items.first { $0.id == id } }

    // MARK: Agents

    /// Keeps the agents' names, icons and kinds from an activity report.
    func noteAgents(_ agents: [AgentActivity]) {
        var next: [String: AgentLook] = [:]
        for a in agents { if let l = a.look { next[a.agent] = l } }
        if next != looks { looks = next }
        let locals = Set(agents.filter(\.isLocal).map(\.agent))
        if locals != localAgents { localAgents = locals }
    }

    /// The agent's given name, or its id.
    func agentName(_ agent: String) -> String {
        if let n = looks[agent]?.name, !n.isEmpty { return n }
        return agent
    }

    func isLocal(_ agent: String) -> Bool { localAgents.contains(agent) }

    /// Fetches the activity once for names, icons and kinds, and the forwarded ports.
    func refreshAgents() async {
        guard let client else { return }
        if let r = try? await client.get("/api/activity", as: ActivityResponse.self) { noteAgents(r.agents) }
        if let me = try? await client.get("/api/me", as: MeResponse.self) { isAdmin = me.admin ?? false }
        if let p = try? await client.get("/api/ports", as: PortsResponse.self) {
            let next = p.agents ?? [:]
            if next != ports { ports = next }
        }
    }

    /// Badge = requests that wait for you; notifications of requests answered elsewhere go away.
    private func syncNotifications() async {
        let center = UNUserNotificationCenter.current()
        try? await center.setBadgeCount(attentionCount)
        let open = Set(items.map(\.id))
        let stale = await center.deliveredNotifications()
            .filter { n in (n.request.content.userInfo["itemId"] as? String).map { !open.contains($0) } ?? false }
            .map(\.request.identifier)
        if !stale.isEmpty { center.removeDeliveredNotifications(withIdentifiers: stale) }
    }

    /// Sends an inbox item's action and refreshes the inbox.
    func act(on itemId: String, button: A2UISurface.Button, context: JSONValue) async throws {
        guard let client else { return }
        try await client.action(name: button.event, surfaceId: itemId, sourceComponentId: button.id, context: context)
        await refreshInbox()
    }
}
