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

        let effect = NSVisualEffectView()
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        // A mask image (rather than a layer corner radius) also clips the
        // behind-window blur and the window shadow to the rounded shape.
        effect.maskImage = Self.roundedMask(radius: 18)

        hosting.translatesAutoresizingMaskIntoConstraints = false
        effect.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: effect.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: effect.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: effect.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: effect.bottomAnchor),
        ])
        contentView = effect
    }

    override var canBecomeKey: Bool { true }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let side = radius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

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
                if timer.id != center.finished.first?.id { Divider() }
                FinishCard(center: center, timer: timer, isFirst: timer.id == center.finished.first?.id)
            }
        }
        .frame(width: 300)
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
                    .stroke(.quaternary, lineWidth: 6)
                Image(systemName: "bell.fill")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(Color.accentColor)
            }
            .frame(width: 64, height: 64)

            VStack(spacing: 4) {
                Text(timer.title.isEmpty ? "Time's up" : timer.title)
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                Text("\(formatDuration(timer.duration)) timer · ended \(formatClockTime(timer.endDate))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(formatTimeAgo(context.date.timeIntervalSince(timer.endDate)))
                        .font(.callout.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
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
                        .buttonStyle(CardButtonStyle())
                        .help("Snooze for \(minutes) min")
                    }
                }
                HStack(spacing: 8) {
                    Button {
                        center.restart(timer, duration: timer.duration)
                    } label: {
                        Text("Repeat").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(CardButtonStyle())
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
        .buttonStyle(CardButtonStyle(isProminent: true))
        // Return dismisses the top card.
        if isFirst {
            button.keyboardShortcut(.defaultAction)
        } else {
            button
        }
    }
}

/// Drawn by hand because system button styles turn gray in a panel that
/// isn't the key window, which this one usually isn't.
private struct CardButtonStyle: ButtonStyle {
    var isProminent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(isProminent ? .semibold : .regular))
            .foregroundStyle(isProminent ? Color.white : Color.primary)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isProminent ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary))
            )
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}
