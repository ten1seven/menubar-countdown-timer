import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: TimerStore!
    private var statusController: StatusItemController!
    private let finishCenter = FinishCenter()
    /// Set when the open URL arrives before launch has finished.
    private var opensPopoverAtLaunch = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        store = TimerStore()

        store.onFire = { [weak self] timer in
            guard let self else { return }
            let announced = NotchbarBridge.finished(timer, remaining: self.store.timers)
            self.finishCenter.timerFinished(timer, announcedElsewhere: announced)
        }
        finishCenter.onRestart = { [weak self] title, seconds in
            _ = self?.store.add(duration: seconds, title: title)
        }

        statusController = StatusItemController(store: store)
        _ = Updater.shared  // starts Sparkle's daily check

        if opensPopoverAtLaunch { statusController.showPopoverDetached() }
    }

    /// `menubartimer://open`, which Notchbar opens when its row for this app is clicked, and
    /// `menubartimer://pause?id=…`, `resume` and `cancel`, from the buttons on its card, and
    /// `again?id=…`, from the time's-up moment.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme == "menubartimer" {
            guard let store,
                  let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
                      .first(where: { $0.name == "id" })?.value.flatMap(UUID.init(uuidString:)) else { continue }
            // The finished timer has left the store, so it is matched against the one last announced.
            if url.host == "again" {
                if let last = NotchbarBridge.takeLastFinished(id) {
                    _ = store.add(duration: last.duration, title: last.title)
                }
                continue
            }
            guard let timer = store.timers.first(where: { $0.id == id }) else { continue }
            switch url.host {
            case "pause": if timer.pausedRemaining == nil { store.pause(id) }
            case "resume": if timer.pausedRemaining != nil { store.resume(id) }
            case "cancel": store.cancel(id)
            default: break
            }
        }
        guard urls.contains(where: { $0.scheme == "menubartimer" && $0.host == "open" }) else { return }
        if let statusController {
            statusController.showPopoverDetached()
        } else {
            opensPopoverAtLaunch = true
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        NotchbarBridge.remove()
    }
}
