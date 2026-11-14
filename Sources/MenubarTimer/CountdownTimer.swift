import Foundation

struct CountdownTimer: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var duration: TimeInterval
    var endDate: Date
    /// Time left when the timer was paused; nil while it is running.
    var pausedRemaining: TimeInterval?

    init(duration: TimeInterval, title: String = "") {
        id = UUID()
        self.title = title
        self.duration = duration
        endDate = Date().addingTimeInterval(duration)
    }

    var isPaused: Bool { pausedRemaining != nil }

    func remaining(at date: Date = Date()) -> TimeInterval {
        if let pausedRemaining { return pausedRemaining }
        return max(0, endDate.timeIntervalSince(date))
    }

    func progress(at date: Date = Date()) -> Double {
        guard duration > 0 else { return 1 }
        return min(1, max(0, 1 - remaining(at: date) / duration))
    }

    func isExpired(at date: Date = Date()) -> Bool {
        !isPaused && endDate <= date
    }
}
