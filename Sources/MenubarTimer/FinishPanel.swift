import AppKit
import SwiftUI

/// Floating card in the middle of the screen listing timers that have gone
/// off. It appears without taking keyboard focus, so it never swallows what
/// the user is typing; once clicked, Return and Esc dismiss it.
final class FinishPanel: NSPanel {
    private let hosting: NSHostingView<FinishCardsView>

    init(center: FinishCenter) {
        hosting = NSHostingView(rootView: FinishCardsView(center: center))
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        isReleasedWhenClosed = false
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        contentView = hosting
    }

    override var canBecomeKey: Bool { true }

    func show() {
        if isVisible {
            fitToContent()
        } else {
            fitToContent(centerOnPointerScreen: true)
            orderFrontRegardless()
        }
    }

    /// Resizes to the cards' natural size. Keeps the current center unless
    /// asked to center on the screen the pointer is on.
    func fitToContent(centerOnPointerScreen: Bool = false) {
        // Let SwiftUI apply the latest list of timers before measuring.
        DispatchQueue.main.async { [self] in
            hosting.layoutSubtreeIfNeeded()
            let size = hosting.fittingSize
            var center = NSPoint(x: frame.midX, y: frame.midY)
            if centerOnPointerScreen || frame.isEmpty {
                let pointer = NSEvent.mouseLocation
                let screen = NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main
                let visible = screen?.visibleFrame ?? .zero
                // Slightly above the middle, where system alerts sit.
                center = NSPoint(x: visible.midX, y: visible.midY + visible.height * 0.08)
            }
            setFrame(
                NSRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height),
                display: true
            )
            invalidateShadow()
        }
    }
}

struct FinishCardsView: View {
    @ObservedObject var center: FinishCenter

    var body: some View {
        VStack(spacing: 0) {
            ForEach(center.finished) { timer in
                if timer.id != center.finished.first?.id { ThemeHairline() }
                FinishCard(center: center, timer: timer, isFirst: timer.id == center.finished.first?.id)
            }
        }
        .frame(width: 300)
        .foregroundStyle(Theme.primary)
        .background(ThemeBackground(accent: .accentColor, glowRadius: 320))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.14)))
        .environment(\.colorScheme, .dark)
        .onExitCommand { center.dismissAll() }
    }
}

private struct FinishCard: View {
    @ObservedObject var center: FinishCenter
    let timer: CountdownTimer
    let isFirst: Bool

    private let snoozeMinutes = [1, 5, 15]

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(Theme.track, lineWidth: 6)
                Image(systemName: "bell.fill")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Color.accentColor)
            }
            .frame(width: 64, height: 64)

            VStack(spacing: 4) {
                Text(timer.title.isEmpty ? "Time's up" : timer.title)
                    .font(.system(size: 17, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                Text("\(formatDuration(timer.duration)) timer · ended \(formatClockTime(timer.endDate))")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(formatTimeAgo(context.date.timeIntervalSince(timer.endDate)))
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Theme.emphasis)
                }
            }

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(snoozeMinutes, id: \.self) { minutes in
                        Button {
                            center.restart(timer, duration: TimeInterval(minutes * 60))
                        } label: {
                            Text("+\(minutes) min").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(ThemeButtonStyle(verticalPadding: 8))
                        .help("Snooze for \(minutes) min")
                    }
                }
                HStack(spacing: 8) {
                    Button {
                        center.restart(timer, duration: timer.duration)
                    } label: {
                        Text("Repeat").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(ThemeButtonStyle(verticalPadding: 8))
                    .help("Start another \(formatDuration(timer.duration)) timer")

                    doneButton
                }
            }
        }
        .padding(20)
    }

    @ViewBuilder
    private var doneButton: some View {
        let button = Button {
            center.dismiss(timer.id)
        } label: {
            Text("Done").frame(maxWidth: .infinity)
        }
        .buttonStyle(ThemeButtonStyle(isProminent: true, verticalPadding: 8))
        // Return dismisses the top card.
        if isFirst {
            button.keyboardShortcut(.defaultAction)
        } else {
            button
        }
    }
}
