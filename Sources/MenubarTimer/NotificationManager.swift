import AppKit
import UserNotifications

/// Posts a notification (with an "Add 5 Minutes" action) when a timer ends.
/// Falls back to an alert when notifications are unavailable or denied.
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    /// Called with (title, seconds) when the user asks to snooze a finished timer.
    var onSnooze: ((String, TimeInterval) -> Void)?

    private let categoryID = "TIMER_DONE"
    private let snoozeActionID = "SNOOZE_5"
    private let snoozeSeconds: TimeInterval = 5 * 60

    /// UNUserNotificationCenter crashes outside a real .app bundle.
    private var isAvailable: Bool {
        Bundle.main.bundleIdentifier != nil
    }

    func setup() {
        guard isAvailable else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let snooze = UNNotificationAction(identifier: snoozeActionID, title: "Add 5 Minutes", options: [])
        let category = UNNotificationCategory(
            identifier: categoryID,
            actions: [snooze],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func timerFinished(_ timer: CountdownTimer) {
        NSSound(named: "Glass")?.play()

        guard isAvailable else {
            showFallbackAlert(for: timer)
            return
        }

        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                switch settings.authorizationStatus {
                case .authorized, .provisional:
                    self.post(for: timer)
                default:
                    self.showFallbackAlert(for: timer)
                }
            }
        }
    }

    // MARK: - Private

    private func post(for timer: CountdownTimer) {
        let content = UNMutableNotificationContent()
        if timer.title.isEmpty {
            content.title = "Time's up"
            content.body = "Your \(formatDuration(timer.duration)) timer is done."
        } else {
            content.title = timer.title
            content.body = "\(formatDuration(timer.duration)) timer is done."
        }
        content.categoryIdentifier = categoryID
        content.userInfo = ["title": timer.title]
        // Sound is played via NSSound above so it also fires with Focus modes on.

        let request = UNNotificationRequest(identifier: timer.id.uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    private func showFallbackAlert(for timer: CountdownTimer) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = timer.title.isEmpty ? "Time's up" : timer.title
        alert.informativeText = "Your \(formatDuration(timer.duration)) timer is done."
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Add 5 Minutes")
        if alert.runModal() == .alertSecondButtonReturn {
            onSnooze?(timer.title, snoozeSeconds)
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == snoozeActionID {
            let title = response.notification.request.content.userInfo["title"] as? String ?? ""
            DispatchQueue.main.async {
                self.onSnooze?(title, self.snoozeSeconds)
            }
        }
        completionHandler()
    }
}
