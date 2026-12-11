import AppKit
import Combine

/// Collects timers that have gone off and shows them in the finish panel
/// until each one is dismissed, repeated, or snoozed.
final class FinishCenter: ObservableObject {
    @Published private(set) var finished: [CountdownTimer] = []

    /// Called to start a new timer (title, duration) for Repeat and snooze.
    var onRestart: ((String, TimeInterval) -> Void)?

    private lazy var panel = FinishPanel(center: self)

    /// `announcedElsewhere` is true when Notchbar is showing the time's-up moment in the notch:
    /// the sound still plays, and the panel stays away.
    func timerFinished(_ timer: CountdownTimer, announcedElsewhere: Bool = false) {
        NSSound(named: "Glass")?.play()
        guard !announcedElsewhere else { return }
        finished.append(timer)
        panel.show()
    }

    func dismiss(_ id: UUID) {
        finished.removeAll { $0.id == id }
        if finished.isEmpty {
            panel.orderOut(nil)
        } else {
            panel.fitToContent()
        }
    }

    func dismissAll() {
        finished.removeAll()
        panel.orderOut(nil)
    }

    /// Starts a fresh timer with the same title, then dismisses the finished one.
    func restart(_ timer: CountdownTimer, duration: TimeInterval) {
        onRestart?(timer.title, duration)
        dismiss(timer.id)
    }
}
