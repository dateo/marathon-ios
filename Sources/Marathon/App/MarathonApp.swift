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
    /// The bottom navigation hides while the keyboard is open (Mobile 3.2).
    @State private var keyboard = false

    var body: some View {
        @Bindable var model = model
        Group {
            if model.config == nil {
                SignInView()
            } else {
                // The bottom navigation (Mobile 3.2): marathon's phone destinations
                // Agents, Inbox, Sessions, then More with everything else.
                // The system tab bar stays hidden (on iOS 26 it is glass whatever
                // its appearance says); BottomNav draws the dateo one.
                TabView(selection: $model.tab) {
                    NavigationStack { AgentsView().toolbar(.hidden, for: .tabBar) }
                        .tag(Tab.agents)
                    NavigationStack(path: $model.inboxPath) { InboxView().toolbar(.hidden, for: .tabBar) }
                        .tag(Tab.inbox)
                    NavigationStack { SessionsView().toolbar(.hidden, for: .tabBar) }
                        .tag(Tab.sessions)
                    NavigationStack { MoreView().toolbar(.hidden, for: .tabBar) }
                        .tag(Tab.more)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if model.fullScreenTasks == 0, !keyboard { BottomNav() }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboard = true }
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboard = false }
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

/// The bottom navigation (Mobile 3.2, BottomNav): `bottomnav-h` plus the safe area
/// on `nav-bg` with a 1 px top border; a 20 pt icon above a `caption` 500 label in
/// `nav-fg`, the active item in `nav-fg-active` with a `marker-w` `brand` bar on
/// its top edge; the Inbox count on `danger` with `brand-ink`, capped at "99+".
struct BottomNav: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            item("Agents", .bot, .agents)
            item("Inbox", .inbox, .inbox, count: model.attentionCount)
            item("Sessions", .messagesSquare, .sessions)
            item("More", .ellipsis, .more)
        }
        .frame(height: Dateo.bottomnavH)
        .background(Theme.navBg.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Theme.navHover).frame(height: 1) }
    }

    private func item(_ title: String, _ icon: Lucide, _ tab: Tab, count: Int = 0) -> some View {
        let active = model.tab == tab
        return Button {
            if model.tab == tab, tab == .inbox { model.inboxPath = [] }
            model.tab = tab
            Haptics.selection()
        } label: {
            VStack(spacing: Dateo.space1) {
                IconView(icon, size: 20)
                    .overlay(alignment: .topTrailing) {
                        if let c = Format.count(count) {
                            Text(c).dateoText(.caption, weight: 500).foregroundStyle(Theme.brandInk)
                                .padding(.horizontal, Dateo.space1 + Dateo.space1 / 2)
                                .frame(minWidth: 18, minHeight: 18)
                                .background(Theme.danger, in: Capsule())
                                .fixedSize()
                                .offset(x: 14, y: -8)
                        }
                    }
                Text(title).dateoText(.caption, weight: 500).lineLimit(1)
            }
            .foregroundStyle(active ? Theme.navFgActive : Theme.navFg)
            .frame(maxWidth: .infinity, minHeight: Theme.targetTouch, maxHeight: .infinity)
            .overlay(alignment: .top) {
                if active { Rectangle().fill(Theme.brand).frame(height: Dateo.markerW) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count > 0 ? "\(title), \(count) waiting" : title)
        .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
    }
}

extension View {
    /// The small marathon symbol at the leading edge of the top bar (Mobile 3.1).
    func brandToolbar() -> some View {
        toolbar {
            ToolbarItem(placement: .topBarLeading) {
                MarathonMark(kind: .symbolSmall, height: 24)
            }.noGlass()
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
            .listRowInsets(rowInsets)
            .listRowSeparatorTint(Theme.navHover)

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
            .listRowInsets(rowInsets)
            .listRowSeparatorTint(Theme.navHover)
        }
        .listStyle(.plain)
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

    private var rowInsets: EdgeInsets { EdgeInsets(top: 0, leading: Dateo.space4, bottom: 0, trailing: Dateo.space4) }

    private var userLine: String {
        guard let c = model.config else { return "Not signed in" }
        if c.isDemo { return "Signed in to the demo" }
        if c.isSSO, let u = c.user, !u.isEmpty { return u }
        return "Signed in with the inbox token"
    }

    private func group(_ title: String) -> some View {
        Text(title).dateoText(.label).foregroundStyle(Theme.navSection).dateoHeader(ground: Theme.navBg)
    }

    private func rowLabel(_ title: String, _ icon: Lucide, count: Int = 0, chevron: Bool = false) -> some View {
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
            if chevron { IconView(.chevronRight, size: 16).foregroundStyle(Theme.navSection) }
        }
        .frame(minHeight: Theme.rowHTouch)
        .contentShape(Rectangle())
    }

    /// A destination that is also in the bottom navigation: it switches to that tab.
    private func tabRow(_ title: String, _ icon: Lucide, _ tab: Tab, count: Int = 0) -> some View {
        Button { model.tab = tab } label: { rowLabel(title, icon, count: count, chevron: true) }
            .buttonStyle(.plain)
    }

    private func link<D: View>(_ title: String, _ icon: Lucide, @ViewBuilder _ destination: () -> D) -> some View {
        // The system disclosure is hidden so every page row has the same Lucide chevron.
        ZStack {
            NavigationLink { destination() } label: { EmptyView() }.opacity(0)
            rowLabel(title, icon, chevron: true)
        }
    }
}
