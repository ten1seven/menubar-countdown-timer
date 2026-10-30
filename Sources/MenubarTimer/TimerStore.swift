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
        timers.min { $0.endDate < $1.endDate }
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

    func setTitle(_ id: UUID, _ title: String) {
        guard let index = timers.firstIndex(where: { $0.id == id }) else { return }
        timers[index].title = title
        save()
    }

    func extend(_ id: UUID, by seconds: TimeInterval) {
        guard let index = timers.firstIndex(where: { $0.id == id }) else { return }
        timers[index].endDate.addTimeInterval(seconds)
        timers[index].duration += seconds
        sortAndSave()
    }

    // MARK: - Private

    private func handleTick() {
        now = Date()
        let fired = timers.filter { $0.isExpired(at: now) }
        guard !fired.isEmpty else { return }
        timers.removeAll { $0.isExpired(at: now) }
        save()
        fired.forEach { onFire?($0) }
    }

    private func sortAndSave() {
        timers.sort { $0.endDate < $1.endDate }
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
        timers = saved.filter { !$0.isExpired() }.sorted { $0.endDate < $1.endDate }
    }
}
