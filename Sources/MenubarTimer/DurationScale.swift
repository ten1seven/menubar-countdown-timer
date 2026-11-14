import Foundation

/// Maps how far the pointer has been dragged down from the menu bar icon
/// to a timer duration. Steps get coarser the farther you drag, so short
/// timers are precise and long ones don't need a huge drag.
enum DurationScale {
    /// Drags shorter than this count as "not yet a timer".
    static let deadZone: CGFloat = 8

    private struct Segment {
        let pointsPerStep: CGFloat
        let step: TimeInterval
        let until: TimeInterval
    }

    private static let normal: [Segment] = [
        Segment(pointsPerStep: 8, step: 60, until: 30 * 60),          // 1 min steps  → 30 min
        Segment(pointsPerStep: 8, step: 5 * 60, until: 60 * 60),      // 5 min steps  → 1 h
        Segment(pointsPerStep: 8, step: 15 * 60, until: 3 * 3600),    // 15 min steps → 3 h
        Segment(pointsPerStep: 8, step: 30 * 60, until: 12 * 3600),   // 30 min steps → 12 h
        Segment(pointsPerStep: 8, step: 3600, until: 24 * 3600),      // 1 h steps    → 24 h
    ]

    /// Used while holding ⌥: 1 min steps past the point where the normal
    /// scale switches to 5 min. Matches the normal scale up to 30 min, so
    /// pressing ⌥ mid-drag doesn't jump.
    private static let fine: [Segment] = [
        Segment(pointsPerStep: 8, step: 60, until: 3 * 3600),         // 1 min steps → 3 h
        Segment(pointsPerStep: 8, step: 5 * 60, until: 24 * 3600),    // 5 min steps → 24 h
    ]

    /// The drag distance at the middle of the step that reaches `duration`,
    /// i.e. where a marker for that duration belongs along the drag. Nil when
    /// the duration is beyond the scale.
    static func distance(forDuration duration: TimeInterval, fine useFine: Bool = false) -> CGFloat? {
        guard duration > 0 else { return nil }
        var points = deadZone
        var total: TimeInterval = 0
        for segment in useFine ? fine : normal {
            if duration <= segment.until {
                let steps = ((duration - total) / segment.step).rounded(.up)
                return points + (CGFloat(steps) - 0.5) * segment.pointsPerStep
            }
            points += CGFloat((segment.until - total) / segment.step) * segment.pointsPerStep
            total = segment.until
        }
        return nil
    }

    static func duration(forDistance distance: CGFloat, fine useFine: Bool = false) -> TimeInterval {
        guard distance > deadZone else { return 0 }
        var remaining = distance - deadZone
        var total: TimeInterval = 0

        for segment in useFine ? fine : normal {
            let stepsInSegment = (segment.until - total) / segment.step
            let pointsInSegment = CGFloat(stepsInSegment) * segment.pointsPerStep
            if remaining >= pointsInSegment {
                total = segment.until
                remaining -= pointsInSegment
            } else {
                let steps = floor(remaining / segment.pointsPerStep) + 1
                return total + TimeInterval(steps) * segment.step
            }
        }
        return total
    }
}
