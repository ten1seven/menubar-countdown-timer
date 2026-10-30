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
        Segment(pointsPerStep: 8, step: 60, until: 15 * 60),          // 1 min steps  → 15 min
        Segment(pointsPerStep: 8, step: 5 * 60, until: 60 * 60),      // 5 min steps  → 1 h
        Segment(pointsPerStep: 8, step: 15 * 60, until: 3 * 3600),    // 15 min steps → 3 h
        Segment(pointsPerStep: 8, step: 30 * 60, until: 12 * 3600),   // 30 min steps → 12 h
        Segment(pointsPerStep: 8, step: 3600, until: 24 * 3600),      // 1 h steps    → 24 h
    ]

    /// Used while holding ⌥ for finer control over short timers.
    private static let fine: [Segment] = [
        Segment(pointsPerStep: 8, step: 15, until: 5 * 60),           // 15 s steps → 5 min
        Segment(pointsPerStep: 8, step: 60, until: 30 * 60),          // 1 min steps → 30 min
        Segment(pointsPerStep: 8, step: 5 * 60, until: 3 * 3600),     // 5 min steps → 3 h
    ]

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
