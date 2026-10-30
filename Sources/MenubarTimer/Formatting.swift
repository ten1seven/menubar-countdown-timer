import Foundation

/// "12:34" or "1:02:03" — used in the menu bar and timer list.
func formatCountdown(_ seconds: TimeInterval) -> String {
    let total = Int(seconds.rounded(.up))
    let h = total / 3600
    let m = (total % 3600) / 60
    let s = total % 60
    return h > 0
        ? String(format: "%d:%02d:%02d", h, m, s)
        : String(format: "%d:%02d", m, s)
}

/// "15 min", "1 h 30 min", "45 s" — used in the drag bubble and notifications.
func formatDuration(_ seconds: TimeInterval) -> String {
    let total = Int(seconds)
    let h = total / 3600
    let m = (total % 3600) / 60
    let s = total % 60
    var parts: [String] = []
    if h > 0 { parts.append("\(h) h") }
    if m > 0 { parts.append("\(m) min") }
    if s > 0 && h == 0 { parts.append("\(s) s") }
    return parts.isEmpty ? "0 s" : parts.joined(separator: " ")
}

/// "3:45 PM" (or "15:45" under a 24-hour locale) — used in the drag bubble
/// to show when a timer would go off.
func formatClockTime(_ date: Date) -> String {
    date.formatted(date: .omitted, time: .shortened)
}
