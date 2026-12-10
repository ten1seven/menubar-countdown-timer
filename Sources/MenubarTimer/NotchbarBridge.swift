import Foundation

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
        var ttl: TimeInterval
    }

    /// Notchbar's folder, or nil when Notchbar isn't installed. We never create it: without Notchbar
    /// this app should leave nothing behind. Checked on every publish, so installing Notchbar later
    /// just works.
    private static var folder: URL? {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "Notchbar/items", directoryHint: .isDirectory)
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue ? url : nil
    }

    /// Called on the store's one-second tick and whenever the timers change. The readout is the end
    /// time rather than the countdown, so it only changes when a timer does: the file is written
    /// then, and otherwise just often enough to stay inside `ttl`. With no timers the file is removed.
    static func publish(_ timers: [CountdownTimer]) {
        guard let folder else { return }
        guard let next = TimerStore.next(in: timers) else {
            if lastWritten != nil { remove() }
            lastWritten = nil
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

        let payload = Payload(bundleId: Bundle.main.bundleIdentifier, text: text,
                              detail: detail.joined(separator: " · "), ttl: ttl)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        guard data != lastWritten || lastWriteDate < .now.addingTimeInterval(-ttl / 3) else { return }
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
