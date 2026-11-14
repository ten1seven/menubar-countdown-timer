import AppKit
import SwiftUI

final class DragOverlayState: ObservableObject {
    @Published var anchor: CGPoint = .zero
    @Published var cursor: CGPoint = .zero
    @Published var label: String = ""
    @Published var detail: String = ""
    @Published var isActive = false
}

/// Full-screen, click-through, non-activating panel that draws the rubber band
/// from the menu bar icon to the pointer plus a bubble with the duration.
final class DragOverlayPanel: NSPanel {
    private let state = DragOverlayState()

    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        let hosting = NSHostingView(rootView: DragOverlayView(state: state))
        hosting.autoresizingMask = [.width, .height]
        contentView = hosting
    }

    func update(anchor: NSPoint, cursor: NSPoint, label: String, detail: String = "", isActive: Bool, on screen: NSScreen) {
        if frame != screen.frame {
            setFrame(screen.frame, display: false)
        }
        // AppKit screen coords (origin bottom-left) → SwiftUI coords (origin top-left).
        func convert(_ p: NSPoint) -> CGPoint {
            CGPoint(x: p.x - screen.frame.minX, y: screen.frame.maxY - p.y)
        }
        state.anchor = convert(anchor)
        state.cursor = convert(cursor)
        state.label = label
        state.detail = detail
        state.isActive = isActive

        if !isVisible { orderFrontRegardless() }
    }

    func hide() {
        orderOut(nil)
    }
}

private struct DragOverlayView: View {
    @ObservedObject var state: DragOverlayState

    var body: some View {
        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: state.anchor)
                path.addLine(to: state.cursor)
            }
            .stroke(
                lineColor,
                style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1, 7])
            )

            Circle()
                .fill(lineColor)
                .frame(width: 7, height: 7)
                .position(state.anchor)

            VStack(spacing: 2) {
                Text(state.label)
                    .font(.system(size: 20, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(state.isActive ? Theme.primary : Theme.secondary)
                if !state.detail.isEmpty {
                    Text(state.detail)
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(
                Capsule().fill(
                    LinearGradient(colors: [Theme.surfaceTop, Theme.surfaceBottom], startPoint: .top, endPoint: .bottom)
                )
            )
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            .shadow(color: .black.opacity(0.18), radius: 10, y: 3)
            .fixedSize()
            .position(x: state.cursor.x, y: state.cursor.y + 38)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ignoresSafeArea()
    }

    private var lineColor: Color {
        state.isActive ? Color.accentColor : Color.secondary.opacity(0.6)
    }
}
