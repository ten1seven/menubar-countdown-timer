import AppKit

/// Publishes the featured timer to Notchbar, a separate app that shows menu bar items hidden behind
/// the notch. Notchbar reads one small JSON file per app from a folder it creates itself.
@MainActor
enum NotchbarBridge {
    private static let fileName = "menubar-timer.json"
    /// Notchbar ignores the file this long after its last write, so a crash doesn't leave an old
    /// end time on show.
    private static let ttl: TimeInterval = 300

    /// Starts non-nil so the first idle publish clears a file left behind by a crash.
    private static var lastWritten: Data? = Data()
    private static var lastWriteDate = Date.distantPast

    private struct Payload: Encodable {
        var bundleId: String?
        var title = "Menubar Timer"
        var text: String
        var detail: String
        /// Absent while idle: that file never goes stale, and nothing rewrites it.
        var ttl: TimeInterval?
        /// Opened by Notchbar when the row is clicked; see `AppDelegate.application(_:open:)`.
        var action = "menubartimer://open"
        /// An SF Symbol Notchbar draws in place of the app icon.
        var symbol: String?
        /// Shown beside the notch while Notchbar's panel is closed.
        var live = true
        /// When the timer ends, in Unix seconds. Notchbar counts down to it itself, so this file
        /// doesn't have to be rewritten every second. Absent while paused.
        var endsAt: Double?
        /// The timer's full length, for Notchbar's progress bar.
        var duration: Double?
        /// Buttons on the Notchbar card.
        var actions: [Button] = []
        /// The last timer to finish. Notchbar opens by itself to show each `id` once.
        var alert: Alert?

        struct Alert: Encodable {
            var id: String
            var text: String
            var detail: String
            /// Stays up until answered: Notchbar is standing in for this app's own time's-up panel.
            var sticky = true
            var actions: [Button]
        }

        struct Button: Encodable {
            var title: String
            /// Absent on a button that only closes the moment.
            var url: String?
        }
    }

    private static var lastFinished: Payload.Alert?
    /// The timer `lastFinished` is about, for its Again button.
    private static var lastFinishedTimer: CountdownTimer?

    /// The finished timer behind an Again press, once: a second press of the same button does nothing.
    static func takeLastFinished(_ id: UUID) -> CountdownTimer? {
        guard let timer = lastFinishedTimer, timer.id == id else { return nil }
        lastFinishedTimer = nil
        return timer
    }

    /// True when Notchbar is running and has a notch to show a moment on. It says so with a marker
    /// file beside its items folder.
    private static var notchbarPresents: Bool {
        guard let folder else { return false }
        let marker = folder.deletingLastPathComponent().appending(path: "presenting")
        return FileManager.default.fileExists(atPath: marker.path)
            && !NSRunningApplication.runningApplications(withBundleIdentifier: "com.jeremyfields.Notchbar").isEmpty
    }

    /// Called when a timer runs out. Returns true when Notchbar will announce it, in which case
    /// this app's own time's-up panel should stay away.
    static func finished(_ timer: CountdownTimer, remaining timers: [CountdownTimer]) -> Bool {
        guard notchbarPresents else { return false }
        let id = timer.id.uuidString
        lastFinishedTimer = timer
        lastFinished = .init(id: id, text: timer.title.isEmpty ? "Timer finished" : "\(timer.title) finished",
                             detail: formatDuration(timer.duration),
                             actions: [.init(title: "Again", url: "menubartimer://again?id=\(id)"),
                                       .init(title: "Done")])
        publish(timers)
        return true
    }

    /// Whether Notchbar is still installed. Its folder outlives it, so the folder alone would keep
    /// this app writing files for nobody after Notchbar has been removed.
    private static var notchbarInstalled: Bool {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.jeremyfields.Notchbar") else { return false }
        return !app.path.contains("/.Trash/")
    }

    /// Notchbar's folder, or nil when Notchbar isn't installed. We never create it: without Notchbar
    /// this app should leave nothing behind. Checked on every publish, so installing Notchbar later
    /// just works.
    private static var folder: URL? {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "Notchbar/items", directoryHint: .isDirectory)
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue && notchbarInstalled ? url : nil
    }

    /// Called on the store's one-second tick and whenever the timers change. The readout is the end
    /// time rather than the countdown, so it only changes when a timer does: the file is written
    /// then, and otherwise just often enough to stay inside `ttl`. With no timers it publishes the
    /// glyph alone, so Notchbar draws the same hourglass whether or not a timer is running.
    static func publish(_ timers: [CountdownTimer]) {
        guard let folder else { return }
        guard let next = TimerStore.next(in: timers) else {
            write(Payload(bundleId: Bundle.main.bundleIdentifier, text: "", detail: "", symbol: "hourglass",
                          live: false, alert: lastFinished), to: folder, refreshEvery: nil)
            return
        }

        let text = if let left = next.pausedRemaining {
            "Paused \(formatCountdown(left))"
        } else {
            "Ends \(formatClockTime(next.endDate))"
        }
        var detail = ["\(formatDuration(next.duration)) timer"]
        if !next.title.isEmpty { detail.insert(next.title, at: 0) }
        if timers.count > 1 { detail.append("+\(timers.count - 1) more") }

        // The buttons name the timer, so one pressed after the featured timer changed acts on the
        // timer the card was showing, or on nothing.
        let paused = next.pausedRemaining != nil
        let payload = Payload(bundleId: Bundle.main.bundleIdentifier, text: text,
                              detail: detail.joined(separator: " · "), ttl: ttl,
                              symbol: paused ? "pause.circle" : "hourglass",
                              endsAt: paused ? nil : next.endDate.timeIntervalSince1970,
                              duration: paused ? nil : next.duration,
                              actions: [.init(title: paused ? "Resume" : "Pause",
                                              url: "menubartimer://\(paused ? "resume" : "pause")?id=\(next.id.uuidString)"),
                                        .init(title: "Cancel", url: "menubartimer://cancel?id=\(next.id.uuidString)")])
        var announced = payload
        announced.alert = lastFinished
        write(announced, to: folder, refreshEvery: ttl / 3)
    }

    private static func write(_ payload: Payload, to folder: URL, refreshEvery interval: TimeInterval?) {
        guard let data = try? JSONEncoder().encode(payload) else { return }
        let due = interval.map { lastWriteDate < .now.addingTimeInterval(-$0) } ?? false
        guard data != lastWritten || due else { return }
        do {
            try data.write(to: folder.appending(path: fileName), options: .atomic)
            lastWritten = data
            lastWriteDate = .now
        } catch {
            NSLog("Menubar Timer: couldn't publish to Notchbar: \(error.localizedDescription)")
        }
    }

    /// On quit, so Notchbar falls back to reading the menu bar item straight away.
    static func remove() {
        guard let folder else { return }
        try? FileManager.default.removeItem(at: folder.appending(path: fileName))
    }
}
