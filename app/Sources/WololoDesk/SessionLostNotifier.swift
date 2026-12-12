import AppKit
import UserNotifications
import WololoKit

/// A macOS notification when a run loses its session while the app watches: its card stays with the runs that wait on
/// the person, and this tells them even with the window closed. Clicking it opens the run. Only from the installed
/// app: outside a bundle (swift run, tests) the notification center is not there.
@MainActor
final class SessionLostNotifier: NSObject, UNUserNotificationCenterDelegate {
    private let openRun: (String) -> Void
    private var isAuthorized: Bool?

    init?(openRun: @escaping (String) -> Void) {
        guard Bundle.main.bundleURL.pathExtension == "app", Bundle.main.bundleIdentifier != nil else { return nil }
        self.openRun = openRun
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func notify(_ run: Run) {
        let es = run.lang == .es
        let title = es ? "\(run.displayTitle) se quedó sin sesión" : "\(run.displayTitle) lost its session"
        let body = activityLine(run, now: Date().timeIntervalSince1970)
        let id = run.id
        if isAuthorized == true { return Self.post(id: id, title: title, body: body) }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            Task { @MainActor in
                self.isAuthorized = granted
                if granted { Self.post(id: id, title: title, body: body) }
            }
        }
    }

    private static func post(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.userInfo = ["run": id]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "session-lost-\(id)", content: content, trigger: nil))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.notification.request.content.userInfo["run"] as? String
        Task { @MainActor in
            if let id { self.openRun(id) }
            completionHandler()
        }
    }

    /// Shown even while the app is in front: the board may be on another project.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
