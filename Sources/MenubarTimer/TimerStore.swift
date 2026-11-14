import Foundation
import Combine

/// Owns the list of running timers, ticks once a second, fires callbacks
/// when timers finish, and persists active timers across relaunches.
final class TimerStore: ObservableObject {
    @Published private(set) var timers: [CountdownTimer] = []
    @Published private(set) var now = Date()

    var onFire: ((CountdownTimer) -> Void)?

    private var tick: Timer?
    private let defaultsKey = "activeTimers"

    init() {
        load()
        let tick = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.handleTick()
        }
        tick.tolerance = 0.1
        // .common so the clock keeps running while menus/popovers track the mouse.
        RunLoop.main.add(tick, forMode: .common)
        self.tick = tick
    }

    var nextTimer: CountdownTimer? {
        Self.next(in: timers)
    }

    /// The timer to feature: the running one that ends soonest, or, when
    /// everything is paused, the paused one with the least time left.
    static func next(in timers: [CountdownTimer]) -> CountdownTimer? {
        timers.min(by: comesBefore)
    }

    /// Running timers by end time, then paused ones by time left.
    private static func comesBefore(_ a: CountdownTimer, _ b: CountdownTimer) -> Bool {
        switch (a.pausedRemaining, b.pausedRemaining) {
        case (nil, nil): return a.endDate < b.endDate
        case (nil, _): return true
        case (_, nil): return false
        case let (x?, y?): return x < y
        }
    }

    @discardableResult
    func add(duration: TimeInterval, title: String = "") -> CountdownTimer {
        let timer = CountdownTimer(duration: duration, title: title)
        timers.append(timer)
        sortAndSave()
        return timer
    }

    func cancel(_ id: UUID) {
        timers.removeAll { $0.id == id }
        save()
    }

    func cancelAll() {
        timers.removeAll()
        save()
    }

    func pause(_ id: UUID) {
        guard let index = timers.firstIndex(where: { $0.id == id }), !timers[index].isPaused else { return }
        timers[index].pausedRemaining = timers[index].remaining(at: Date())
        sortAndSave()
    }

    func resume(_ id: UUID) {
        guard let index = timers.firstIndex(where: { $0.id == id }),
              let left = timers[index].pausedRemaining else { return }
        timers[index].endDate = Date().addingTimeInterval(left)
        timers[index].pausedRemaining = nil
        sortAndSave()
    }

    func togglePause(_ id: UUID) {
        guard let timer = timers.first(where: { $0.id == id }) else { return }
        if timer.isPaused { resume(id) } else { pause(id) }
    }

    func setTitle(_ id: UUID, _ title: String) {
        guard let index = timers.firstIndex(where: { $0.id == id }) else { return }
        timers[index].title = title
        save()
    }

    // MARK: - Private

    private func handleTick() {
        now = Date()
        let fired = timers.filter { $0.isExpired(at: now) }
        guard !fired.isEmpty else { return }
        timers.removeAll { $0.isExpired(at: now) }
        save()
        // Defer so the menu bar redraws (clearing the finished timer) before
        // the time's-up dialog opens and blocks the run loop.
        DispatchQueue.main.async { [weak self] in
            fired.forEach { self?.onFire?($0) }
        }
    }

    private func sortAndSave() {
        timers.sort(by: Self.comesBefore)
        save()
    }

    private func save() {
        let data = try? JSONEncoder().encode(timers)
        UserDefaults.standard.set(data, forKey: defaultsKey)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let saved = try? JSONDecoder().decode([CountdownTimer].self, from: data) else { return }
        // Timers that ran out while the app was closed are dropped silently.
        timers = saved.filter { !$0.isExpired() }.sorted(by: Self.comesBefore)
    }
}
