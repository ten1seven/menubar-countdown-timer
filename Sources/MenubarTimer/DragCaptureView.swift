import AppKit
import os

private let log = Logger(subsystem: "com.jeremyfields.MenubarTimer", category: "gesture")

/// Transparent view laid over the status bar button that turns a press-and-drag
/// into a timer gesture while a plain click/right-click still behaves normally.
///
/// On recent macOS the menu bar is owned by a system process. When the user
/// presses a status item, the app receives a synthesized `mouseDown` + `mouseUp`
/// pair right away and never sees any drag events. So instead of relying on
/// event delivery, this view polls the global mouse position and button state
/// (which need no special permission) until the physical button is released.
final class DragCaptureView: NSView {
    var onClick: (() -> Void)?
    var onRightClick: (() -> Void)?
    /// Called continuously while dragging with (vertical distance in points, pointer location in screen coords).
    var onDragChanged: ((CGFloat, NSPoint) -> Void)?
    /// Called when the mouse is released after a drag with the final vertical distance.
    var onDragEnded: ((CGFloat) -> Void)?
    /// Called when the user presses Escape mid-drag. No timer is created.
    var onDragCancelled: (() -> Void)?

    private let dragThreshold: CGFloat = 4
    private let pollInterval: TimeInterval = 1.0 / 60.0

    private var pollTimer: Timer?
    private var start: NSPoint = .zero
    private var isDragging = false
    private var isCancelled = false
    private var distance: CGFloat = 0

    private let escapeKeyCode: CGKeyCode = 53

    private var isLeftButtonDown: Bool {
        NSEvent.pressedMouseButtons & 1 != 0
    }

    /// Key events never reach the app during the drag (it isn't the active
    /// app), but the key's physical state can be read without permission.
    private var isEscapeDown: Bool {
        CGEventSource.keyState(.combinedSessionState, key: escapeKeyCode)
    }

    override func mouseDown(with event: NSEvent) {
        let location = NSEvent.mouseLocation
        log.debug("mouseDown at \(location.x),\(location.y) buttonHeld=\(self.isLeftButtonDown)")
        guard isLeftButtonDown else {
            // The button was already released (fast click): nothing to track.
            onClick?()
            return
        }
        beginTracking(from: location)
    }

    // The synthesized mouseUp arrives together with mouseDown; the real release
    // is detected by polling instead.
    override func mouseUp(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) {}

    override func rightMouseDown(with event: NSEvent) {
        log.debug("rightMouseDown")
        onRightClick?()
    }

    // MARK: - Tracking

    private func beginTracking(from location: NSPoint) {
        pollTimer?.invalidate()
        start = location
        isDragging = false
        isCancelled = false
        distance = 0

        let timer = Timer(timeInterval: pollInterval, repeats: true) { [weak self] _ in
            self?.poll()
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    private func poll() {
        let location = NSEvent.mouseLocation
        distance = start.y - location.y
        if !isDragging, hypot(location.x - start.x, location.y - start.y) > dragThreshold {
            isDragging = true
            log.debug("drag started")
        }

        if isDragging, !isCancelled, isEscapeDown {
            isCancelled = true
            log.debug("drag cancelled with Escape")
            onDragCancelled?()
        }

        if isLeftButtonDown {
            if isDragging, !isCancelled { onDragChanged?(distance, location) }
            return
        }

        pollTimer?.invalidate()
        pollTimer = nil
        log.debug("released dragging=\(self.isDragging) cancelled=\(self.isCancelled) distance=\(self.distance)")
        if isCancelled {
            return
        } else if isDragging {
            onDragEnded?(distance)
        } else {
            onClick?()
        }
    }
}
