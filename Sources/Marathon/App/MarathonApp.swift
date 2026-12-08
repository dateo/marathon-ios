import SwiftUI

@main
struct MarathonApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel.shared

    init() {
        Appearance.apply()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(model.scheme.scheme)
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase

    var body: some View {
        @Bindable var model = model
        Group {
            if model.config == nil {
                SignInView()
            } else {
                // The bottom navigation (Mobile 3.2): marathon's phone destinations
                // Agents, Inbox, Sessions, then More with everything else.
                TabView(selection: $model.tab) {
                    NavigationStack { AgentsView() }
                        .tabItem { Label(tab: "Agents", lucide: .bot) }
                        .tag(Tab.agents)
                    NavigationStack(path: $model.inboxPath) { InboxView() }
                        .tabItem { Label(tab: "Inbox", lucide: .inbox) }
                        .badge(Format.count(model.attentionCount).map { Text($0) })
                        .tag(Tab.inbox)
                    NavigationStack { SessionsView() }
                        .tabItem { Label(tab: "Sessions", lucide: .messagesSquare) }
                        .tag(Tab.sessions)
                    NavigationStack { MoreView() }
                        .tabItem { Label(tab: "More", lucide: .ellipsis) }
                        .tag(Tab.more)
                }
                // The inbox stays live while the app is in the foreground; in the
                // background, push notifications from the stack take over.
                .task(id: phase == .active ? model.config?.baseURL : nil) {
                    guard phase == .active else { return }
                    await model.runInbox()
                }
                // Names, icons and ports of the agents, for every page.
                .task(id: phase == .active ? model.config?.baseURL : nil) {
                    while phase == .active, !Task.isCancelled {
                        await model.refreshAgents()
                        try? await Task.sleep(for: .seconds(30))
                    }
                }
            }
        }
    }
}

extension View {
    /// The small marathon symbol at the leading edge of the top bar (Mobile 3.1).
    func brandToolbar() -> some View {
        toolbar {
            if #available(iOS 26, *) {
                // Without glass on iOS 26 (UIDesignRequiresCompatibility already turns it off).
                ToolbarItem(placement: .topBarLeading) {
                    MarathonMark(kind: .symbolSmall, height: 24)
                }
                .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .topBarLeading) {
                    MarathonMark(kind: .symbolSmall, height: 24)
                }
            }
        }
    }
}

/// More: the full map of marathon in the sidebar's order (the bottom navigation's
/// destinations included), then the colour scheme, the user and Sign out. On
/// `nav-bg`, like the sidebar, with `row-h-touch` rows.
struct MoreView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmSignOut = false

    var body: some View {
        @Bindable var model = model
        List {
            Section {
                tabRow("Agents", .bot, .agents)
                link("Sessions", .messagesSquare) { SessionsView() }
                tabRow("Inbox", .inbox, .inbox, count: model.attentionCount)
                link("Usage", .chartColumn) { UsageView() }
                link("Containers", .container) { ContainersView() }
                link("MCP servers", .plug) { MCPView() }
                link("Teams", .users) { TeamsView() }
                link("Artifacts", .library) { ArtifactsView() }
                link("Channels", .radioTower) { ChannelsView() }
                link("Settings", .settings) { SettingsView() }
            } header: { group("Pages") }
            .listRowBackground(Theme.navBg)

            Section {
                Picker(selection: $model.scheme) {
                    ForEach(SchemeChoice.allCases) { Text($0.title).tag($0) }
                } label: {
                    rowLabel("Colour scheme", .sun)
                }
                .pickerStyle(.menu)
                .tint(Theme.navFg)
                .frame(minHeight: Theme.rowHTouch)
                HStack(spacing: Dateo.space3) {
                    IconView(.circleUser, size: 20).foregroundStyle(Theme.navFg)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(userLine).dateoText(.label).foregroundStyle(Theme.navFgActive)
                        if let stack = model.config?.baseURL.host {
                            Text(stack).dateoText(.caption).foregroundStyle(Theme.navSection)
                        }
                    }
                }
                .frame(minHeight: Theme.rowHTouch)
                .accessibilityElement(children: .combine)
                Button { confirmSignOut = true } label: { rowLabel("Sign out", .logOut) }
                    .frame(minHeight: Theme.rowHTouch)
            } header: { group("You") }
            .listRowBackground(Theme.navBg)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.navBg)
        .environment(\.defaultMinListRowHeight, Theme.rowHTouch)
        .confirmationDialog("Sign out of this stack?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) { Task { await model.signOut() } }
        } message: {
            Text("This phone stops getting alerts from the stack until you sign in again.")
        }
        .navigationTitle("More")
        .brandToolbar()
        .dateoScreen()
    }

    private var userLine: String {
        guard let c = model.config else { return "Not signed in" }
        if c.isDemo { return "Signed in to the demo" }
        if c.isSSO, let u = c.user, !u.isEmpty { return u }
        return "Signed in with the inbox token"
    }

    private func group(_ title: String) -> some View {
        Text(title).dateoText(.caption, weight: 600).foregroundStyle(Theme.navSection).textCase(.uppercase)
    }

    private func rowLabel(_ title: String, _ icon: Lucide, count: Int = 0) -> some View {
        HStack(spacing: Dateo.space3) {
            IconView(icon, size: 20).foregroundStyle(Theme.navFg)
            Text(title).dateoText(.label).foregroundStyle(Theme.navFgActive)
            Spacer(minLength: 0)
            if let c = Format.count(count) {
                Text(c).dateoText(.caption, weight: 500).foregroundStyle(Theme.brandInk)
                    .padding(.horizontal, Dateo.space2)
                    .frame(minHeight: Theme.badgeH)
                    .background(Theme.danger, in: Capsule())
                    .accessibilityLabel("\(count) waiting")
            }
        }
        .frame(minHeight: Theme.rowHTouch)
        .contentShape(Rectangle())
    }

    /// A destination that is also in the bottom navigation: it switches to that tab.
    private func tabRow(_ title: String, _ icon: Lucide, _ tab: Tab, count: Int = 0) -> some View {
        Button { model.tab = tab } label: { rowLabel(title, icon, count: count) }
            .buttonStyle(.plain)
    }

    private func link<D: View>(_ title: String, _ icon: Lucide, @ViewBuilder _ destination: () -> D) -> some View {
        NavigationLink { destination() } label: { rowLabel(title, icon) }
    }
}
