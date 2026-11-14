import AppKit
import SwiftUI

final class DragOverlayState: ObservableObject {
    @Published var anchor: CGPoint = .zero
    @Published var cursor: CGPoint = .zero
    @Published var label: String = ""
    @Published var detail: String = ""
    @Published var isActive = false
    /// Marker for the next meeting along the drag; nil when there is none.
    @Published var notch: CGPoint?
    @Published var notchLabel: String = ""
    @Published var isSnapped = false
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

    /// - Parameter notch: screen position and label of the next-meeting
    ///   marker, and whether the drag is currently snapped to it.
    func update(
        anchor: NSPoint,
        cursor: NSPoint,
        label: String,
        detail: String = "",
        isActive: Bool,
        notch: (point: NSPoint, label: String, isSnapped: Bool)? = nil,
        on screen: NSScreen
    ) {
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
        state.notch = notch.map { convert($0.point) }
        state.notchLabel = notch?.label ?? ""
        state.isSnapped = notch?.isSnapped ?? false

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

            if let notch = state.notch {
                // Next meeting: a tick under the icon with its name beside it.
                Capsule()
                    .fill(state.isSnapped ? Color.accentColor : Color.secondary)
                    .frame(width: 14, height: 3)
                    .position(notch)

                Label(state.notchLabel, systemImage: "calendar")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .lineLimit(1)
                    .foregroundStyle(state.isSnapped ? Color.white : Color.primary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        Capsule().fill(state.isSnapped ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.regularMaterial))
                    )
                    .overlay(Capsule().strokeBorder(.quaternary, lineWidth: state.isSnapped ? 0 : 1))
                    .frame(maxWidth: 240, alignment: .trailing)
                    .fixedSize()
                    // Right edge sits just left of the tick.
                    .alignmentGuide(.leading) { $0.width }
                    .offset(x: notch.x - 14, y: notch.y - 11)
            }

            VStack(spacing: 2) {
                Text(state.label)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(state.isActive ? Color.primary : Color.secondary)
                if !state.detail.isEmpty {
                    Text(state.detail)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(Capsule().fill(.regularMaterial))
            .overlay(Capsule().strokeBorder(.quaternary, lineWidth: 1))
            .shadow(color: .black.opacity(0.18), radius: 10, y: 3)
            .fixedSize()
            .position(x: state.cursor.x, y: state.cursor.y + 42)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ignoresSafeArea()
    }

    private var lineColor: Color {
        state.isActive ? Color.accentColor : Color.secondary.opacity(0.6)
    }
}
