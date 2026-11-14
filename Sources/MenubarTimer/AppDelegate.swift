import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: TimerStore!
    private var statusController: StatusItemController!
    private let finishCenter = FinishCenter()

    func applicationDidFinishLaunching(_ notification: Notification) {
        store = TimerStore()

        store.onFire = { [weak self] timer in
            self?.finishCenter.timerFinished(timer)
        }
        finishCenter.onRestart = { [weak self] title, seconds in
            _ = self?.store.add(duration: seconds, title: title)
        }

        statusController = StatusItemController(store: store)
        CalendarProvider.shared.sync()
    }
}
