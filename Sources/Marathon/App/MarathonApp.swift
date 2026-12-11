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
                // The pages end where the bar starts: a safe-area inset (on a TabView or
                // a ZStack) left the end of every list under the bar. Each root stays
                // alive (with its navigation) and only the active one shows.
                VStack(spacing: 0) {
                    ZStack {
                        tabRoot(.agents) { NavigationStack { AgentsView() } }
                        tabRoot(.inbox) { NavigationStack(path: $model.inboxPath) { InboxView() } }
                        tabRoot(.sessions) { NavigationStack { SessionsView() } }
                        tabRoot(.more) { NavigationStack { MorePageView(page: model.morePage) }.id(model.morePage) }
                    }
                    if model.showsBottomNavigation, !keyboard { BottomNav() }
                }
                // While a full-screen task takes the bar's place, the window shows
                // for a frame: the page ground there instead of black.
                .background(Theme.bgPage.ignoresSafeArea())
                .sheet(isPresented: $model.showMore) { MoreSheet() }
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

extension RootView {
    /// One destination's root, hidden (and out of reach) while another is active.
    private func tabRoot(_ tab: Tab, @ViewBuilder content: () -> some View) -> some View {
        let on = model.tab == tab
        return content()
            .environment(\.tab, tab)
            .opacity(on ? 1 : 0)
            .allowsHitTesting(on)
            .accessibilityHidden(!on)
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
        // More opens the sheet and keeps the tab; it is active while a page under More shows.
        let active = model.tab == tab
        return Button {
            if tab == .more { model.showMore = true; Haptics.selection(); return }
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

/// The page under More that was chosen last, as the root of the `more` tab.
struct MorePageView: View {
    var page: MorePage
    var body: some View {
        Group {
            switch page {
            case .usage: UsageView()
            case .containers: ContainersView()
            case .mcp: MCPView()
            case .teams: TeamsView()
            case .artifacts: ArtifactsView()
            case .channels: ChannelsView()
            case .settings: SettingsView()
            }
        }
        .brandToolbar()
    }
}

/// More (Mobile 3.2): the full map of marathon as a bottom sheet to 90 % on
/// `nav-bg`, in the sidebar's order (the bottom navigation's destinations
/// included), groups collapsible, then the colour scheme, the user and Sign out.
/// Choosing an entry closes the sheet.
struct MoreSheet: View {
    @Environment(AppModel.self) private var model
    @State private var confirmSignOut = false
    @State private var pagesOpen = true
    @State private var youOpen = true

    var body: some View {
        @Bindable var model = model
        List {
            Section {
                if pagesOpen {
                    tabRow("Agents", .bot, .agents)
                    tabRow("Sessions", .messagesSquare, .sessions)
                    tabRow("Inbox", .inbox, .inbox, count: model.attentionCount)
                    ForEach(MorePage.allCases) { p in
                        Button { open(p) } label: {
                            rowLabel(p.title, p.icon, chevron: true, current: model.tab == .more && model.morePage == p)
                        }
                        .buttonStyle(.plain)
                    }
                }
            } header: { group("Pages", open: $pagesOpen) }
            .listRowBackground(Theme.navBg)
            .listRowInsets(rowInsets)
            .listRowSeparatorTint(Theme.navHover)

            Section {
                if youOpen {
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
                        .buttonStyle(.plain)
                }
            } header: { group("You", open: $youOpen) }
            .listRowBackground(Theme.navBg)
            .listRowInsets(rowInsets)
            .listRowSeparatorTint(Theme.navHover)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.navBg)
        .environment(\.defaultMinListRowHeight, Theme.rowHTouch)
        .dateoText(.body)
        .tint(Theme.brand)
        .confirmationDialog("Sign out of this stack?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) { model.showMore = false; Task { await model.signOut() } }
        } message: {
            Text("This phone stops getting alerts from the stack until you sign in again.")
        }
        .padding(.top, Dateo.space4)
        .presentationDetents([.fraction(0.9)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.navBg)
        .accessibilityLabel("More")
    }

    private var rowInsets: EdgeInsets { EdgeInsets(top: 0, leading: Dateo.space4, bottom: 0, trailing: Dateo.space4) }

    private var userLine: String {
        guard let c = model.config else { return "Not signed in" }
        if c.isDemo { return "Signed in to the demo" }
        if c.isSSO, let u = c.user, !u.isEmpty { return u }
        return "Signed in with the inbox token"
    }

    private func open(_ p: MorePage) {
        model.morePage = p
        model.tab = .more
        model.showMore = false
    }

    /// A collapsible group heading.
    private func group(_ title: String, open: Binding<Bool>) -> some View {
        Button { open.wrappedValue.toggle() } label: {
            HStack(spacing: Dateo.space2) {
                Text(title).dateoText(.label)
                Spacer(minLength: 0)
                IconView(open.wrappedValue ? .chevronUp : .chevronDown, size: 16)
            }
            .foregroundStyle(Theme.navSection)
            .frame(minHeight: Theme.targetTouch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(open.wrappedValue ? "Expanded" : "Collapsed")
        .padding(.top, -Dateo.space4)
        .padding(.bottom, -Dateo.space2)
        .dateoHeader(ground: Theme.navBg)
    }

    private func rowLabel(_ title: String, _ icon: Lucide, count: Int = 0, chevron: Bool = false, current: Bool = false) -> some View {
        HStack(spacing: Dateo.space3) {
            IconView(icon, size: 20).foregroundStyle(current ? Theme.navFgActive : Theme.navFg)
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
        // The current page: `nav-hover` ground with the `brand` marker, as in the sidebar.
        .background(alignment: .leading) {
            if current {
                ZStack(alignment: .leading) {
                    Theme.navHover.padding(.horizontal, -Dateo.space4)
                    Rectangle().fill(Theme.brand).frame(width: Dateo.markerW).padding(.leading, -Dateo.space4)
                }
            }
        }
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    /// A destination that is also in the bottom navigation: it switches to that tab.
    private func tabRow(_ title: String, _ icon: Lucide, _ tab: Tab, count: Int = 0) -> some View {
        Button { model.tab = tab; model.showMore = false } label: {
            rowLabel(title, icon, count: count, chevron: true, current: model.tab == tab)
        }
        .buttonStyle(.plain)
    }
}
