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
                // Order of tasks (dateo, marathon): the inbox and the agents first,
                // then conversations and sessions, then usage, then the stack.
                TabView(selection: $model.tab) {
                    NavigationStack(path: $model.inboxPath) { InboxView() }
                        .tabItem { Label("Inbox", lucide: .inbox) }
                        .badge(model.items.count)
                        .tag(Tab.inbox)
                    NavigationStack { AgentsView() }
                        .tabItem { Label("Agents", lucide: .bot) }
                        .tag(Tab.agents)
                    NavigationStack { SessionsView() }
                        .tabItem { Label("Sessions", lucide: .messagesSquare) }
                        .tag(Tab.sessions)
                    NavigationStack { UsageView() }
                        .tabItem { Label("Usage", lucide: .chartColumn) }
                        .tag(Tab.usage)
                    NavigationStack { MoreView() }
                        .tabItem { Label("More", lucide: .ellipsis) }
                        .tag(Tab.more)
                }
                .tint(Theme.brand)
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
    /// The small marathon symbol at the leading edge of the frame bar (top bar on phones).
    func brandToolbar() -> some View {
        toolbar {
            ToolbarItem(placement: .topBarLeading) {
                MarathonMark(kind: .symbolSmall, height: 24, onDark: true)
            }
        }
    }
}

struct MoreView: View {
    var body: some View {
        List {
            Section {
                NavigationLink { ArtifactsView() } label: { row("Artifacts", .library) }
            } header: { SectionHeader("Library") }
            .dateoRow()
            Section {
                NavigationLink { ContainersView() } label: { row("Containers", .container) }
                NavigationLink { MCPView() } label: { row("MCP servers", .plug) }
            } header: { SectionHeader("Stack") }
            .dateoRow()
            Section {
                NavigationLink { TeamsView() } label: { row("Teams", .users) }
                NavigationLink { ChannelsView() } label: { row("Channels", .radioTower) }
            } header: { SectionHeader("phei") }
            .dateoRow()
            Section {
                NavigationLink { SettingsView() } label: { row("Settings", .settings) }
            }
            .dateoRow()
        }
        .dateoList()
        .navigationTitle("More")
        .brandToolbar()
        .dateoScreen()
    }

    private func row(_ title: String, _ icon: Lucide) -> some View {
        HStack(spacing: Theme.space(3)) {
            IconView(icon, size: 20).foregroundStyle(Theme.fgMuted)
            Text(title).font(.bodyText)
        }
        .frame(minHeight: Theme.targetTouch)
    }
}
