import AppKit
import Combine
import SwiftUI
import os

private let log = Logger(subsystem: "com.jeremyfields.MenubarTimer", category: "status")

/// The menu bar item: handles the drag gesture, shows the countdown in the
/// menu bar, and presents the timers popover and context menu.
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let statusItem: NSStatusItem
    private let store: TimerStore
    private let overlay = DragOverlayPanel()
    private let popover = NSPopover()
    private var cancellables = Set<AnyCancellable>()
    private var outsideClickMonitor: Any?
    private var deactivationObserver: NSObjectProtocol?
    /// Next calendar event, looked up once at the start of each drag.
    private var dragMeeting: CalendarProvider.Meeting?
    private var isDragInProgress = false

    init(store: TimerStore) {
        self.store = store
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        guard let button = statusItem.button else { return }
        button.image = MenuBarIcon.idle
        button.imagePosition = .imageLeading
        button.toolTip = "Click for timers · Drag down to start one"

        log.debug("button bounds at init: \(button.bounds.width)x\(button.bounds.height)")
        let capture = DragCaptureView(frame: button.bounds)
        capture.autoresizingMask = [.width, .height]
        capture.onClick = { [weak self] in self?.togglePopover() }
        capture.onRightClick = { [weak self] in self?.showContextMenu() }
        capture.onDragChanged = { [weak self] distance, location in
            self?.dragChanged(distance: distance, location: location)
        }
        capture.onDragEnded = { [weak self] distance in
            self?.dragEnded(distance: distance)
        }
        capture.onDragCancelled = { [weak self] in
            self?.isDragInProgress = false
            self?.overlay.hide()
        }
        button.addSubview(capture)

        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        // @Published emits before the property changes, so use the emitted
        // values rather than reading the store back (which would be a tick stale).
        store.$now
            .combineLatest(store.$timers)
            .sink { [weak self] now, timers in self?.refreshTitle(now: now, timers: timers) }
            .store(in: &cancellables)

        // Redraw right away when "Show Time in Menu Bar" is toggled.
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.refreshTitle(now: self.store.now, timers: self.store.timers)
            }
            .store(in: &cancellables)
    }

    // MARK: - Menu bar title

    private func refreshTitle(now: Date, timers: [CountdownTimer]) {
        guard let button = statusItem.button else { return }
        guard let next = TimerStore.next(in: timers) else {
            button.image = MenuBarIcon.idle
            button.title = ""
            return
        }
        let remaining = next.remaining(at: now)
        // The last minute of a running timer is drawn in orange.
        let isUrgent = !next.isPaused && remaining <= 60
        button.image = MenuBarIcon.ring(
            remaining: 1 - next.progress(at: now),
            isPaused: next.isPaused,
            isUrgent: isUrgent
        )

        var parts: [String] = []
        if MenuBarIcon.showsTime { parts.append(formatCountdown(remaining)) }
        if timers.count > 1 { parts.append("+\(timers.count - 1)") }
        // Paused digits stay full strength; the pause bars in the ring carry the state.
        let color: NSColor = isUrgent ? .systemOrange : .labelColor
        button.attributedTitle = NSAttributedString(
            string: parts.joined(separator: " "),
            attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular),
                .foregroundColor: color,
            ]
        )
    }

    // MARK: - Drag gesture

    private var useFineSteps: Bool {
        NSEvent.modifierFlags.contains(.option)
    }

    private func dragChanged(distance: CGFloat, location: NSPoint) {
        guard let button = statusItem.button,
              let window = button.window,
              let screen = window.screen ?? NSScreen.main else { return }

        let buttonRect = window.convertToScreen(button.convert(button.bounds, to: nil))
        let anchor = NSPoint(x: buttonRect.midX, y: buttonRect.minY - 2)

        if !isDragInProgress {
            isDragInProgress = true
            dragMeeting = CalendarProvider.shared.nextMeeting()
            CalendarProvider.shared.sync()
        }

        let duration = DurationScale.duration(forDistance: distance, fine: useFineSteps)
        let snap = meetingSnap(forDistance: distance)
        let label: String
        var detail = ""
        if distance <= 0 {
            label = "Release to cancel"
        } else if duration == 0 {
            label = "Drag down…"
        } else if let snap, snap.isSnapped {
            // Whole minutes read better than "41 min 37 s" while aiming.
            label = formatDuration(max(60, (snap.duration / 60).rounded() * 60))
            // The marker beside the drag already names the meeting.
            detail = "Until \(formatClockTime(snap.meeting.start))"
        } else {
            label = formatDuration(duration)
            detail = "Ends \(formatClockTime(Date().addingTimeInterval(duration)))"
        }

        // The drag distance is measured from where the press began, so the
        // marker's height is the pointer's height plus what is left to drag.
        let notch = snap.map { snap in
            (
                point: NSPoint(x: anchor.x, y: location.y + distance - snap.distance),
                label: "\(shortened(snap.meeting.title)) · \(formatClockTime(snap.meeting.start))",
                isSnapped: snap.isSnapped
            )
        }

        log.debug("dragChanged distance=\(distance) duration=\(duration) label=\(label)")
        overlay.update(anchor: anchor, cursor: location, label: label, detail: detail, isActive: duration > 0, notch: notch, on: screen)
    }

    private func dragEnded(distance: CGFloat) {
        overlay.hide()
        isDragInProgress = false
        let duration = DurationScale.duration(forDistance: distance, fine: useFineSteps)
        log.debug("dragEnded distance=\(distance) duration=\(duration)")
        guard duration > 0 else { return }
        if let snap = meetingSnap(forDistance: distance), snap.isSnapped {
            store.add(duration: snap.duration, title: snap.meeting.title)
        } else {
            store.add(duration: duration)
        }
        showPopover()
    }

    /// Where the next meeting sits along the drag, and whether `distance`
    /// falls on the same step of the scale (in which case the drag snaps to
    /// the meeting's exact start). Nil without a meeting within reach.
    private func meetingSnap(forDistance distance: CGFloat)
        -> (meeting: CalendarProvider.Meeting, duration: TimeInterval, distance: CGFloat, isSnapped: Bool)? {
        guard let meeting = dragMeeting else { return nil }
        let untilStart = meeting.start.timeIntervalSinceNow
        guard untilStart >= 60,
              let notch = DurationScale.distance(forDuration: untilStart, fine: useFineSteps) else { return nil }
        let isSnapped = distance > DurationScale.deadZone
            && DurationScale.duration(forDistance: distance, fine: useFineSteps)
                == DurationScale.duration(forDistance: notch, fine: useFineSteps)
        return (meeting, untilStart, notch, isSnapped)
    }

    private func shortened(_ title: String, limit: Int = 28) -> String {
        title.count > limit ? title.prefix(limit - 1).trimmingCharacters(in: .whitespaces) + "…" : title
    }

    // MARK: - Popover

    private func togglePopover() {
        if popover.isShown {
            closePopover()
        } else {
            showPopover()
        }
    }

    private func closePopover() {
        popover.performClose(nil)
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        let view = TimersPopoverView(store: store) {
            NSApp.terminate(nil)
        }
        popover.contentViewController = NSHostingController(rootView: view)
        CalendarProvider.shared.sync()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        startWatchingForDismissal()
    }

    // The transient behavior alone isn't reliable once a menu inside the
    // popover has opened another app (e.g. System Settings): the popover then
    // stays up until the status item is clicked. So also close it when the app
    // deactivates or the user clicks anywhere outside it.
    private func startWatchingForDismissal() {
        stopWatchingForDismissal()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.closePopover()
        }
        deactivationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.closePopover()
        }
    }

    private func stopWatchingForDismissal() {
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
            self.outsideClickMonitor = nil
        }
        if let deactivationObserver {
            NotificationCenter.default.removeObserver(deactivationObserver)
            self.deactivationObserver = nil
        }
    }

    func popoverDidClose(_ notification: Notification) {
        stopWatchingForDismissal()
    }

    // MARK: - Context menu

    private func showContextMenu() {
        guard let button = statusItem.button else { return }
        let menu = NSMenu()

        let cancelAll = NSMenuItem(title: "Cancel All Timers", action: #selector(cancelAllTimers), keyEquivalent: "")
        cancelAll.target = self
        cancelAll.isEnabled = !store.timers.isEmpty
        menu.addItem(cancelAll)

        let showTime = NSMenuItem(title: "Show Time in Menu Bar", action: #selector(toggleShowTime), keyEquivalent: "")
        showTime.target = self
        showTime.state = MenuBarIcon.showsTime ? .on : .off
        menu.addItem(showTime)

        if LaunchAtLogin.isAvailable {
            let login = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
            login.target = self
            login.state = LaunchAtLogin.isEnabled ? .on : .off
            menu.addItem(login)
        }

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Menubar Timer", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func cancelAllTimers() {
        store.cancelAll()
    }

    @objc private func toggleShowTime() {
        UserDefaults.standard.set(!MenuBarIcon.showsTime, forKey: MenuBarIcon.showTimeKey)
    }

    @objc private func toggleLaunchAtLogin() {
        LaunchAtLogin.toggle()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
