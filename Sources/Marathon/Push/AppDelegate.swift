import UIKit
import UserNotifications

/// APNs callbacks and notification handling: a tap opens the request; Allow,
/// Deny, Reply and the quick answers (Yes, No, 1 to 4) answer it without opening
/// the app; a silent push removes the notifications of settled items.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Task { @MainActor in
            let model = AppModel.shared
            model.push.registerCategories()
            await model.push.refreshAuthorization()
            // The token can change; register again on every launch once signed in.
            if model.config != nil, model.push.authorization == .authorized {
                application.registerForRemoteNotifications()
            }
        }
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in await AppModel.shared.push.didRegister(token: deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Task { @MainActor in AppModel.shared.push.didFail(error) }
    }

    /// A silent push from the broker: `withdraw` names items that left the inbox
    /// after their notification went out (answered elsewhere, or by nobody), so
    /// their notifications go.
    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        let gone = Set(userInfo["withdraw"] as? [String] ?? [])
        guard !gone.isEmpty else { completionHandler(.noData); return }
        Task { @MainActor in
            let center = UNUserNotificationCenter.current()
            let stale = await center.deliveredNotifications()
                .filter { n in (n.request.content.userInfo["itemId"] as? String).map(gone.contains) ?? false }
                .map(\.request.identifier)
            if !stale.isEmpty { center.removeDeliveredNotifications(withIdentifiers: stale) }
            await AppModel.shared.refreshInbox() // the badge, and any other settled item
            completionHandler(stale.isEmpty ? .noData : .newData)
        }
    }

    // MARK: UNUserNotificationCenterDelegate

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        Task { @MainActor in await AppModel.shared.refreshInbox() }
        completionHandler([.banner, .list, .sound, .badge])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        guard let itemId = info["itemId"] as? String else { completionHandler(); return }
        let action = response.actionIdentifier
        let typed = (response as? UNTextInputNotificationResponse)?.userText
        // A quick answer (QUICK0…QUICK3): the action the broker put in the payload for this button.
        let quick = action.hasPrefix(PushManager.quickActionPrefix)
            ? Int(action.dropFirst(PushManager.quickActionPrefix.count)).flatMap { Self.quickAnswer(info, $0) } : nil

        Task { @MainActor in
            defer { completionHandler() }
            let model = AppModel.shared
            switch action {
            case PushManager.allowAction:
                await Self.answer(itemId, "permission.allow", "allow", [:])
            case PushManager.denyAction:
                await Self.answer(itemId, "permission.deny", "deny", ["reason": ""])
            case PushManager.replyAction:
                let text = (typed ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { return }
                await Self.answer(itemId, "idle.reply", "reply", ["open": [], "choice": [], "prompt": .string(text)])
            case let a where a.hasPrefix(PushManager.quickActionPrefix):
                // Sent as it is: the broker alone decides what the answer means.
                guard let quick, let name = quick["name"]?.string else { return }
                await Self.answer(itemId, name, "push", quick["context"] ?? [:])
            default:
                model.tab = .inbox
                model.inboxPath = [itemId]
            }
        }
    }

    /// The payload's quick answer n, `{name, context}`.
    static func quickAnswer(_ info: [AnyHashable: Any], _ n: Int) -> JSONValue? {
        guard let list = info["quick"], JSONSerialization.isValidJSONObject(list),
              let data = try? JSONSerialization.data(withJSONObject: list),
              let value = try? JSONDecoder().decode(JSONValue.self, from: data)
        else { return nil }
        return value[n]
    }

    /// Sends an answer from a notification; if it fails, says so in a new
    /// notification that opens the request.
    @MainActor
    private static func answer(_ itemId: String, _ name: String, _ source: String, _ context: JSONValue) async {
        guard let client = AppModel.shared.client else { return }
        do {
            try await client.action(name: name, surfaceId: itemId, sourceComponentId: source, context: context)
            await AppModel.shared.refreshInbox()
        } catch {
            let c = UNMutableNotificationContent()
            c.title = "Your answer was not sent"
            c.body = "\(Problem.plain(error.localizedDescription)) Open the request to answer it again."
            c.userInfo = ["itemId": itemId]
            c.sound = .default
            try? await UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: "failed-\(itemId)", content: c, trigger: nil))
        }
    }
}
