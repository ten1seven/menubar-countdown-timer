import AppKit
import SwiftUI

/// Floating "Time's up" cards that stay on screen until dismissed. System
/// notification banners auto-hide (and only the user can switch them to the
/// persistent "Alerts" style), so this is the reliable way to not miss a timer.
final class TimerDonePanelController {
    static let shared = TimerDonePanelController()

    /// Called with (title, seconds) when the user asks for more time.
    var onSnooze: ((String, TimeInterval) -> Void)?

    private var panels: [NSPanel] = []
    private let width: CGFloat = 340
    private let margin: CGFloat = 12
    private let spacing: CGFloat = 8

    func show(for timer: CountdownTimer) {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: 100),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let view = TimerDoneView(
            timer: timer,
            onSnooze: { [weak self, weak panel] in
                self?.onSnooze?(timer.title, 5 * 60)
                if let panel { self?.dismiss(panel) }
            },
            onDismiss: { [weak self, weak panel] in
                if let panel { self?.dismiss(panel) }
            }
        )
        let hosting = NSHostingView(rootView: view)
        hosting.frame.size = NSSize(width: width, height: hosting.fittingSize.height)
        panel.contentView = hosting
        panel.setContentSize(hosting.frame.size)

        panels.append(panel)
        layoutPanels()
        panel.orderFrontRegardless()
    }

    private func dismiss(_ panel: NSPanel) {
        panel.orderOut(nil)
        panels.removeAll { $0 === panel }
        layoutPanels()
    }

    /// Stack cards top-center under the menu bar, newest on top. Top-center
    /// keeps them clear of system notification banners in the top-right.
    private func layoutPanels() {
        guard let screen = NSScreen.main else { return }
        let area = screen.visibleFrame
        var y = area.maxY - margin
        for panel in panels.reversed() {
            let height = panel.frame.height
            y -= height
            panel.setFrameOrigin(NSPoint(x: area.midX - width / 2, y: y))
            y -= spacing
        }
    }
}

private struct TimerDoneView: View {
    let timer: CountdownTimer
    var onSnooze: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "hourglass.bottomhalf.filled")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 32)

            VStack(alignment: .leading, spacing: 4) {
                Text(timer.title.isEmpty ? "Time's up" : timer.title)
                    .font(.headline)
                    .lineLimit(2)
                Text(timer.title.isEmpty
                     ? "Your \(formatDuration(timer.duration)) timer is done."
                     : "\(formatDuration(timer.duration)) timer is done.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    Button("Add 5 Minutes", action: onSnooze)
                    Button("Dismiss", action: onDismiss)
                        .keyboardShortcut(.defaultAction)
                }
                .controlSize(.small)
                .padding(.top, 6)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(width: 340, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.quaternary, lineWidth: 1)
        )
    }
}
