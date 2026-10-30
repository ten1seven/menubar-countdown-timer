import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: TimerStore!
    private var statusController: StatusItemController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        store = TimerStore()

        store.onFire = { timer in
            NotificationManager.shared.timerFinished(timer)
        }
        NotificationManager.shared.onSnooze = { [weak self] title, seconds in
            _ = self?.store.add(duration: seconds, title: title)
        }
        NotificationManager.shared.setup()

        statusController = StatusItemController(store: store)
    }
}
