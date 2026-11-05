import AppKit

/// Shows a centered "Time's up" dialog with an "Add 5 Minutes" option when a
/// timer ends. The dialog stays until dismissed and shows the app icon.
final class NotificationManager {
    static let shared = NotificationManager()

    /// Called with (title, seconds) when the user asks to snooze a finished timer.
    var onSnooze: ((String, TimeInterval) -> Void)?

    private let snoozeSeconds: TimeInterval = 5 * 60

    func timerFinished(_ timer: CountdownTimer) {
        NSSound(named: "Glass")?.play()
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
}
