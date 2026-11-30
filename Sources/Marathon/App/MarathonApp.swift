import SwiftUI

@main
struct MarathonApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel.shared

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
                TabView(selection: $model.tab) {
                    NavigationStack(path: $model.inboxPath) { InboxView() }
                        .tabItem { Label("Inbox", systemImage: "tray") }
                        .badge(model.items.count)
                        .tag(Tab.inbox)
                    NavigationStack { AgentsView() }
                        .tabItem { Label("Agents", systemImage: "person.3") }
                        .tag(Tab.agents)
                    NavigationStack { SessionsView() }
                        .tabItem { Label("Sessions", systemImage: "list.bullet.rectangle") }
                        .tag(Tab.sessions)
                    NavigationStack { UsageView() }
                        .tabItem { Label("Usage", systemImage: "chart.bar") }
                        .tag(Tab.usage)
                    NavigationStack { MoreView() }
                        .tabItem { Label("More", systemImage: "ellipsis.circle") }
                        .tag(Tab.more)
                }
                // The inbox stays live while the app is in the foreground; in the
                // background, APNs pushes from the broker take over.
                .task(id: phase == .active ? model.config?.baseURL : nil) {
                    guard phase == .active else { return }
                    await model.runInbox()
                }
            }
        }
    }
}

struct MoreView: View {
    var body: some View {
        List {
            NavigationLink { ContainersView() } label: { Label("Containers", systemImage: "shippingbox") }
            NavigationLink { MCPView() } label: { Label("MCP servers", systemImage: "point.3.connected.trianglepath.dotted") }
            NavigationLink { SettingsView() } label: { Label("Settings", systemImage: "gear") }
        }
        .navigationTitle("More")
    }
}
