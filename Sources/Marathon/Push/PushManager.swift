import Foundation
import Observation
import UIKit
import UserNotifications

/// Registers the device with APNs and the broker (`/api/push/register`), and
/// defines the notification actions.
@MainActor
@Observable
final class PushManager {
    enum State: Equatable {
        case unknown
        case denied
        case registering
        case registered
        case failed(String)
    }

    private(set) var state: State = .unknown
    private(set) var deviceToken: String?
    private(set) var authorization: UNAuthorizationStatus = .notDetermined

    static let permissionCategory = "MARATHON_PERMISSION"
    static let idleCategory = "MARATHON_IDLE"
    static let allowAction = "ALLOW"
    static let denyAction = "DENY"
    static let replyAction = "REPLY"

    /// Quick answers: button n sends the payload's `quick[n]`, the A2UI action the
    /// broker chose for it (broker/pushanswer.go). iOS shows only buttons that were
    /// registered before the push arrived, so the labels are fixed: Yes and No, or
    /// 1 to 4 with the options numbered in the alert body.
    static let quickActionPrefix = "QUICK"

    func registerCategories() {
        let allow = UNNotificationAction(identifier: Self.allowAction, title: "Allow",
                                         options: [.authenticationRequired])
        let deny = UNNotificationAction(identifier: Self.denyAction, title: "Deny",
                                        options: [.authenticationRequired, .destructive])
        let reply = UNTextInputNotificationAction(identifier: Self.replyAction, title: "Reply",
                                                  options: [.authenticationRequired],
                                                  textInputButtonTitle: "Send", textInputPlaceholder: "Next prompt…")
        func quick(_ titles: [String]) -> [UNNotificationAction] {
            titles.enumerated().map { i, title in
                UNNotificationAction(identifier: "\(Self.quickActionPrefix)\(i)", title: title, options: [.authenticationRequired])
            }
        }
        func numbers(_ n: Int) -> [String] { (1...n).map(String.init) }
        var categories: Set<UNNotificationCategory> = [
            UNNotificationCategory(identifier: Self.permissionCategory, actions: [allow, deny], intentIdentifiers: []),
            UNNotificationCategory(identifier: Self.idleCategory, actions: [reply], intentIdentifiers: []),
            UNNotificationCategory(identifier: "MARATHON_YESNO", actions: quick(["Yes", "No"]), intentIdentifiers: []),
            UNNotificationCategory(identifier: "MARATHON_IDLE_YESNO", actions: quick(["Yes", "No"]) + [reply], intentIdentifiers: []),
        ]
        for n in 2...4 {
            categories.insert(UNNotificationCategory(identifier: "MARATHON_PICK\(n)", actions: quick(numbers(n)), intentIdentifiers: []))
        }
        for n in 2...3 { // Reply takes the fourth button
            categories.insert(UNNotificationCategory(identifier: "MARATHON_IDLE_PICK\(n)", actions: quick(numbers(n)) + [reply],
                                                     intentIdentifiers: []))
        }
        UNUserNotificationCenter.current().setNotificationCategories(categories)
    }

    func refreshAuthorization() async {
        authorization = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        if authorization == .denied { state = .denied }
    }

    /// Asks for permission (once) and registers for remote notifications.
    func enable() async {
        let center = UNUserNotificationCenter.current()
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .badge, .sound])
            await refreshAuthorization()
            guard granted else { state = .denied; return }
        } catch {
            state = .failed(error.localizedDescription)
            return
        }
        state = .registering
        UIApplication.shared.registerForRemoteNotifications()
    }

    // Called by the app delegate.
    func didRegister(token: Data) async {
        let hex = token.map { String(format: "%02x", $0) }.joined()
        deviceToken = hex
        guard let client = AppModel.shared.client else { return }
        let body: JSONValue = [
            "token": .string(hex),
            "environment": .string(Self.apsEnvironment),
            "device": .string(UIDevice.current.name),
            "topic": .string(Bundle.main.bundleIdentifier ?? ""),
        ]
        do {
            try await client.post("/api/push/register", body)
            state = .registered
        } catch {
            state = .failed("The stack did not register this phone: \(error.localizedDescription) Try Register this phone again.")
        }
    }

    func didFail(_ error: Error) {
        state = .failed("Apple did not register this phone for notifications: \(error.localizedDescription) Try Register this phone again.")
    }

    func unregister() async {
        guard let token = deviceToken, let client = AppModel.shared.client else { return }
        _ = try? await client.post("/api/push/unregister", ["token": JSONValue.string(token)])
        state = .unknown
    }

    func sendTest() async throws -> String {
        guard let client = AppModel.shared.client else { return "" }
        var body: JSONValue = [:]
        if let t = deviceToken { body = ["token": .string(t)] }
        let r = try await client.post("/api/push/test", body)
        let results = r["results"]?.array ?? []
        if results.isEmpty { return "No phone is registered with the stack. Register this phone again, then send the test." }
        return results.map { res in
            res["ok"]?.bool == true ? "Sent." : "Not sent: \(res["reason"]?.string ?? "the stack gave status \(res["status"]?.string ?? "unknown")")."
        }.joined(separator: "\n")
    }

    /// `development` or `production`, from the provisioning profile the app was
    /// signed with (xtool development builds use the APNs sandbox). App Store and
    /// TestFlight installs carry no embedded profile and always use production.
    static let apsEnvironment: String = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision")
        else { return "production" }
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .isoLatin1),
              let key = text.range(of: "<key>aps-environment</key>"),
              let open = text.range(of: "<string>", range: key.upperBound..<text.endIndex),
              let close = text.range(of: "</string>", range: open.upperBound..<text.endIndex)
        else { return "development" }
        return String(text[open.upperBound..<close.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }()
}
