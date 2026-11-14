import AppKit

/// Draws the menu bar's countdown ring: a faint full track with a solid arc
/// for the time left, draining clockwise from 12 o'clock like the popover ring.
enum MenuBarIcon {
    static let showTimeKey = "showTimeInMenuBar"

    /// Whether the countdown digits are shown beside the ring (default on).
    static var showsTime: Bool {
        UserDefaults.standard.object(forKey: showTimeKey) as? Bool ?? true
    }

    static let idle: NSImage? = {
        // The hourglass glyph is narrow, so at the default size it looks
        // smaller than neighboring menu bar icons; render it a bit larger.
        let config = NSImage.SymbolConfiguration(pointSize: 17, weight: .medium)
        let image = NSImage(systemSymbolName: "hourglass", accessibilityDescription: "Timer")?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        return image
    }()

    /// - Parameters:
    ///   - remaining: fraction of the timer still left, 0...1.
    ///   - isPaused: draws a dimmed arc with pause bars in the middle.
    ///   - isUrgent: draws in orange instead of the menu bar's own color.
    static func ring(remaining: Double, isPaused: Bool, isUrgent: Bool) -> NSImage {
        let side: CGFloat = 18
        let lineWidth: CGFloat = 2.25
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            // Template images only use alpha, so the color matters just when urgent.
            let color: NSColor = isUrgent ? .systemOrange : .black
            let center = NSPoint(x: rect.midX, y: rect.midY)
            let radius = (side - lineWidth) / 2 - 1

            let track = NSBezierPath()
            track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
            track.lineWidth = lineWidth
            color.withAlphaComponent(0.3).setStroke()
            track.stroke()

            let fraction = min(1, max(0, remaining))
            if fraction > 0 {
                let arc = NSBezierPath()
                arc.appendArc(
                    withCenter: center,
                    radius: radius,
                    startAngle: 90,
                    endAngle: 90 - 360 * fraction,
                    clockwise: true
                )
                arc.lineWidth = lineWidth
                arc.lineCapStyle = .round
                color.withAlphaComponent(isPaused ? 0.55 : 1).setStroke()
                arc.stroke()
            }

            if isPaused {
                color.setFill()
                let barWidth: CGFloat = 1.75, barHeight: CGFloat = 5.5, gap: CGFloat = 1.75
                for x in [center.x - gap / 2 - barWidth, center.x + gap / 2] {
                    NSBezierPath(
                        roundedRect: NSRect(x: x, y: center.y - barHeight / 2, width: barWidth, height: barHeight),
                        xRadius: 0.6, yRadius: 0.6
                    ).fill()
                }
            }
            return true
        }
        image.isTemplate = !isUrgent
        image.accessibilityDescription = isPaused ? "Timer paused" : "Timer running"
        return image
    }
}
