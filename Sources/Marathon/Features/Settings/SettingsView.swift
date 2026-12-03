import SwiftUI
import UIKit

/// The connection, push notifications, sign-out and the licences.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var status: JSONValue?
    @State private var testResult: String?
    @State private var busy = false
    @State private var confirmSignOut = false

    var body: some View {
        List {
            Section {
                fact("Stack", model.config?.baseURL.absoluteString ?? "—", mono: true)
                if model.config?.isDemo == true {
                    fact("Signed in to", "the demo (sample data)")
                } else if model.config?.isSSO == true {
                    fact("Signed in as", model.config?.user ?? "—")
                    fact("Session ends", model.config?.expires.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "—")
                } else {
                    fact("Signed in with", "the inbox token")
                }
            } header: { SectionHeader("Sign-in") }
            .dateoRow()

            Section {
                HStack {
                    Text("This phone").font(.labelText)
                    Spacer()
                    let p = pushBadge
                    StatusBadge(word: p.word, tone: p.tone, icon: p.icon)
                }
                if case .failed(let e) = model.push.state { Text(e).font(.captionText).foregroundStyle(Theme.danger) }
                if let s = status {
                    HStack {
                        Text("The stack sends alerts").font(.labelText)
                        Spacer()
                        StatusBadge(word: s["enabled"]?.bool == true ? "Yes" : "Not set up", tone: s["enabled"]?.bool == true ? .success : .warning)
                    }
                    if let e = s["error"]?.string, !e.isEmpty { Text(e).font(.captionText).foregroundStyle(Theme.danger) }
                    ForEach(Array((s["devices"]?.array ?? []).enumerated()), id: \.offset) { _, d in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(d["device"]?.string ?? "Device").font(.tableText)
                            Text("\(d["environment"]?.string ?? "") · …\(d["tokenSuffix"]?.string ?? "")").font(.dataSmall).foregroundStyle(Theme.fgSubtle)
                            if let e = d["lastError"]?.string, !e.isEmpty { Text(e).font(.captionText).foregroundStyle(Theme.danger) }
                        }
                    }
                }
                if model.push.authorization == .denied {
                    Button { openSettings() } label: { ButtonLabel("Allow notifications in Settings", icon: .bell) }
                        .buttonStyle(.standard)
                } else {
                    Button { Task { await model.push.enable(); await loadStatus() } } label: { ButtonLabel("Register this phone again", icon: .refreshCw) }
                        .buttonStyle(.standard)
                }
                Button { Task { await test() } } label: { ButtonLabel("Send a test notification", icon: .bell, busy: busy) }
                    .buttonStyle(.standard)
                    .disabled(busy)
                if let testResult { Text(testResult).font(.captionText).foregroundStyle(Theme.fgMuted) }
            } header: {
                SectionHeader("Notifications")
            } footer: {
                Text("The stack alerts this phone through Apple when a new request lands in the inbox. The stack's owner sets it up with BROKER_APNS_* (docs/how-to/get-push-notifications-on-iphone.md).")
                    .font(.captionText).foregroundStyle(Theme.fgSubtle)
            }
            .dateoRow()

            Section {
                Button { confirmSignOut = true } label: { ButtonLabel("Sign out", icon: .logOut) }
                    .buttonStyle(.dangerOutline)
            }
            .listRowBackground(Color.clear)

            Section {
                fact("Version", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
                fact("Alerts through", PushManager.apsEnvironment == "production" ? "Apple (production)" : "Apple (development)")
                NavigationLink { LicencesView() } label: {
                    Text("Licences").font(.labelText).foregroundStyle(Theme.fg)
                }
            } footer: {
                HStack { Spacer(); MarathonMark(kind: .wordmarkByDateo, height: 36); Spacer() }.padding(.top, Theme.space(4))
            }
            .dateoRow()
        }
        .dateoList()
        .confirmationDialog("Sign out of this stack?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) { Task { await model.signOut() } }
        } message: {
            Text("This phone stops getting alerts from the stack until you sign in again.")
        }
        .navigationTitle("Settings")
        .dateoScreen()
        .task { await loadStatus() }
    }

    private func fact(_ label: String, _ value: String, mono: Bool = false) -> some View {
        LabeledContent {
            Text(value).font(mono ? .data : .tableText).foregroundStyle(Theme.fgMuted).lineLimit(1).truncationMode(.middle)
        } label: {
            Text(label).font(.labelText).foregroundStyle(Theme.fg)
        }
    }

    private var pushBadge: KindBadge {
        switch model.push.state {
        case .unknown: return KindBadge(word: "Not registered", tone: .neutral)
        case .denied: return KindBadge(word: "Notifications off", tone: .warning, icon: .bell)
        case .registering: return KindBadge(word: "Registering…", tone: .info, icon: .loaderCircle)
        case .registered: return KindBadge(word: "Registered", tone: .success, icon: .circleCheck)
        case .failed: return KindBadge(word: "Not registered", tone: .danger, icon: .circleX)
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }

    private func loadStatus() async {
        status = try? await model.client?.get("/api/push/status", as: JSONValue.self)
    }

    private func test() async {
        busy = true
        defer { busy = false }
        do {
            testResult = try await model.push.sendTest()
        } catch {
            testResult = error.localizedDescription
        }
        await loadStatus()
    }
}
