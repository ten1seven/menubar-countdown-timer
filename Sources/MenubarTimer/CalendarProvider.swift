import AppKit
import EventKit
import os

private let log = Logger(subsystem: "com.jeremyfields.MenubarTimer", category: "calendar")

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

    /// Replaced once access is granted: a store created before the user
    /// allows calendar access keeps returning no events.
    private var eventStore = EKEventStore()

    private var syncTimer: Timer?

    private init() {
        // macOS syncs server calendars (Google, Exchange) on its own slow
        // schedule, so an event added a few minutes ago may be missing.
        // Nudge it regularly so the next meeting is there when a drag starts.
        let timer = Timer(timeInterval: 120, repeats: true) { [weak self] _ in self?.sync() }
        timer.tolerance = 20
        RunLoop.main.add(timer, forMode: .common)
        syncTimer = timer
    }

    /// Asks macOS to pull recent changes from calendar servers. The result
    /// arrives in the background, so it helps the next lookup, not this one.
    func sync() {
        guard isEnabled else { return }
        eventStore.refreshSourcesIfNecessary()
    }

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
            DispatchQueue.main.async { self.sync() }
        case .notDetermined:
            NSApp.activate(ignoringOtherApps: true)
            eventStore.requestFullAccessToEvents { [weak self] granted, _ in
                DispatchQueue.main.async {
                    if granted { self?.eventStore = EKEventStore() }
                    finish(granted)
                    self?.sync()
                }
            }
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
        let status = EKEventStore.authorizationStatus(for: .event)
        log.info("setting=\(UserDefaults.standard.bool(forKey: Self.enabledKey)) status=\(status.rawValue)")
        guard isEnabled else { return nil }
        let predicate = eventStore.predicateForEvents(
            withStart: now,
            end: now.addingTimeInterval(24 * 3600),
            calendars: nil
        )
        let all = eventStore.events(matching: predicate)
        let upcoming = all.filter { event in
            guard !event.isAllDay, event.status != .canceled, event.startDate > now else { return false }
            let me = event.attendees?.first { $0.isCurrentUser }
            return me?.participantStatus != .declined
        }
        log.info("calendars=\(self.eventStore.calendars(for: .event).count) events in 24h=\(all.count) usable=\(upcoming.count)")
        guard let event = upcoming.min(by: { $0.startDate < $1.startDate }) else { return nil }
        let title = (event.title ?? "").trimmingCharacters(in: .whitespaces)
        return Meeting(title: title.isEmpty ? "Meeting" : title, start: event.startDate)
    }
}
