import AppKit
import EventKit

/// Looks up the next calendar event so a drag can snap to "until my next
/// meeting". Off until the user turns it on, which is when macOS asks for
/// calendar access.
final class CalendarProvider {
    static let shared = CalendarProvider()
    static let enabledKey = "snapToNextMeeting"

    struct Meeting: Equatable {
        let title: String
        let start: Date
    }

    private let eventStore = EKEventStore()

    private var hasAccess: Bool {
        EKEventStore.authorizationStatus(for: .event) == .fullAccess
    }

    var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: Self.enabledKey) && hasAccess
    }

    /// Turns the feature on, asking for calendar access if needed.
    /// Calls back on the main queue with whether it ended up enabled.
    func enable(completion: @escaping (Bool) -> Void) {
        let finish: (Bool) -> Void = { granted in
            DispatchQueue.main.async {
                UserDefaults.standard.set(granted, forKey: Self.enabledKey)
                completion(granted)
            }
        }
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess:
            finish(true)
        case .notDetermined:
            NSApp.activate(ignoringOtherApps: true)
            eventStore.requestFullAccessToEvents { granted, _ in finish(granted) }
        default:
            // Previously refused: macOS won't ask again, so open the setting.
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                NSWorkspace.shared.open(url)
            }
            finish(false)
        }
    }

    func disable() {
        UserDefaults.standard.set(false, forKey: Self.enabledKey)
    }

    /// The next timed event starting within 24 hours that hasn't been
    /// declined or canceled. Nil when the feature is off or nothing is coming.
    func nextMeeting(after now: Date = Date()) -> Meeting? {
        guard isEnabled else { return nil }
        let predicate = eventStore.predicateForEvents(
            withStart: now,
            end: now.addingTimeInterval(24 * 3600),
            calendars: nil
        )
        let upcoming = eventStore.events(matching: predicate).filter { event in
            guard !event.isAllDay, event.status != .canceled, event.startDate > now else { return false }
            let me = event.attendees?.first { $0.isCurrentUser }
            return me?.participantStatus != .declined
        }
        guard let event = upcoming.min(by: { $0.startDate < $1.startDate }) else { return nil }
        let title = (event.title ?? "").trimmingCharacters(in: .whitespaces)
        return Meeting(title: title.isEmpty ? "Meeting" : title, start: event.startDate)
    }
}
