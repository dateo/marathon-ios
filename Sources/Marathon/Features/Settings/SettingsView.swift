import SwiftUI
import UIKit

/// The connection, push notifications and sign-out.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var status: JSONValue?
    @State private var testResult: String?
    @State private var busy = false

    var body: some View {
        Form {
            Section("Broker") {
                LabeledContent("Address", value: model.config?.baseURL.absoluteString ?? "—")
            }
            Section {
                LabeledContent("This device", value: pushState)
                if let s = status {
                    LabeledContent("Broker sends pushes", value: s["enabled"]?.bool == true ? "Yes" : "No")
                    if let e = s["error"]?.string, !e.isEmpty { Text(e).font(.caption).foregroundStyle(.red) }
                    ForEach(Array((s["devices"]?.array ?? []).enumerated()), id: \.offset) { _, d in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(d["device"]?.string ?? "Device").font(.subheadline)
                            Text("\(d["environment"]?.string ?? "") · …\(d["tokenSuffix"]?.string ?? "")")
                                .font(.caption).foregroundStyle(.secondary)
                            if let e = d["lastError"]?.string, !e.isEmpty { Text(e).font(.caption).foregroundStyle(.red) }
                        }
                    }
                }
                if model.push.authorization == .denied {
                    Button("Allow notifications in Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                } else {
                    Button("Register again") { Task { await model.push.enable(); await loadStatus() } }
                }
                Button {
                    Task { await test() }
                } label: {
                    HStack { if busy { ProgressView() }; Text("Send a test notification") }
                }
                .disabled(busy)
                if let testResult { Text(testResult).font(.caption) }
            } header: {
                Text("Push notifications")
            } footer: {
                Text("The broker pushes through Apple (APNs) when a new request lands in the inbox. It needs BROKER_APNS_* set up, see docs/how-to/get-push-notifications-on-iphone.md.")
            }
            Section {
                Button("Sign out", role: .destructive) { Task { await model.signOut() } }
            }
            Section {
                LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
                LabeledContent("APNs environment", value: PushManager.apsEnvironment)
            }
        }
        .navigationTitle("Settings")
        .task { await loadStatus() }
    }

    private var pushState: String {
        switch model.push.state {
        case .unknown: return "Not registered"
        case .denied: return "Notifications off"
        case .registering: return "Registering…"
        case .registered: return "Registered"
        case .failed(let e): return e
        }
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
