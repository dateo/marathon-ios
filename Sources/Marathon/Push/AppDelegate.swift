import UIKit
import UserNotifications

/// APNs callbacks and notification handling: a tap opens the request, Allow,
/// Deny and Reply answer it without opening the app.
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
            default:
                model.tab = .inbox
                model.inboxPath = [itemId]
            }
        }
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
            c.title = "Answer not sent"
            c.body = error.localizedDescription
            c.userInfo = ["itemId": itemId]
            c.sound = .default
            try? await UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: "failed-\(itemId)", content: c, trigger: nil))
        }
    }
}
