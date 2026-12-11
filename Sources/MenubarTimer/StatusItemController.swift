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
    /// An invisible 1pt window for the popover to hang from when it's opened by URL.
    private lazy var detachedAnchor: NSPanel = {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.contentView = NSView()
        return panel
    }()

    init(store: TimerStore) {
        self.store = store
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        guard let button = statusItem.button else { return }
        button.image = MenuBarIcon.idle
        button.imagePosition = .imageLeading
        // No toolTip: the menu bar is drawn out of process, so AppKit tracks the tooltip against
        // the button's local window rather than where the item is drawn, and it pops up (and
        // sticks) in the middle of the screen. The popover's empty state carries the hint.
        button.setAccessibilityHelp("Click for timers. Drag down to start one.")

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
            self?.overlay.hide()
        }
        button.addSubview(capture)

        popover.behavior = .transient
        // The content is always dark; match the popover's own frame and arrow.
        popover.appearance = NSAppearance(named: .darkAqua)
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
        // Always on the main thread: the store's tick and both sinks run on the main run loop.
        MainActor.assumeIsolated { NotchbarBridge.publish(timers) }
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

        let duration = DurationScale.duration(forDistance: distance, fine: useFineSteps)
        let label: String
        var detail = ""
        if distance <= 0 {
            label = "Release to cancel"
        } else if duration == 0 {
            label = "Drag down…"
        } else {
            label = formatDuration(duration)
            detail = "Ends \(formatClockTime(Date().addingTimeInterval(duration)))"
        }

        log.debug("dragChanged distance=\(distance) duration=\(duration) label=\(label)")
        overlay.update(anchor: anchor, cursor: location, label: label, detail: detail, isActive: duration > 0, on: screen)
    }

    private func dragEnded(distance: CGFloat) {
        overlay.hide()
        let duration = DurationScale.duration(forDistance: distance, fine: useFineSteps)
        log.debug("dragEnded distance=\(distance) duration=\(duration)")
        guard duration > 0 else { return }
        store.add(duration: duration)
        showPopover()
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
        showPopover(from: button)
    }

    /// Shows the popover without the status item, which macOS may not have drawn at all (it drops
    /// items that don't fit beside the notch): top centre of the screen the mouse is on, just
    /// below the menu bar.
    func showPopoverDetached() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main,
              let anchor = detachedAnchor.contentView else { return }
        detachedAnchor.setFrame(NSRect(x: screen.frame.midX, y: screen.visibleFrame.maxY - 1, width: 1, height: 1), display: false)
        detachedAnchor.orderFrontRegardless()
        showPopover(from: anchor)
    }

    private func showPopover(from anchor: NSView) {
        let view = TimersPopoverView(store: store) {
            NSApp.terminate(nil)
        }
        popover.contentViewController = NSHostingController(rootView: view)
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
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
        detachedAnchor.orderOut(nil)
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
        if Updater.shared.isAvailable {
            let update = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
            update.target = self
            update.isEnabled = Updater.shared.canCheckForUpdates
            menu.addItem(update)
        }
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

    @objc private func checkForUpdates() {
        Updater.shared.checkForUpdates()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
