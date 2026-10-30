import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: TimerStore!
    private var statusController: StatusItemController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        store = TimerStore()

        store.onFire = { timer in
            NotificationManager.shared.timerFinished(timer)
            TimerDonePanelController.shared.show(for: timer)
        }
        let snooze: (String, TimeInterval) -> Void = { [weak self] title, seconds in
            _ = self?.store.add(duration: seconds, title: title)
        }
        NotificationManager.shared.onSnooze = snooze
        TimerDonePanelController.shared.onSnooze = snooze
        NotificationManager.shared.setup()

        statusController = StatusItemController(store: store)
    }
}
