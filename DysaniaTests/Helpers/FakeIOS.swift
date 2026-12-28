import class AlarmKit.AlarmManager
@testable import Dysania
import Foundation
import Synchronization
import Testing

/// The rings iOS keeps. They only go off when a test says so with `ring()`, like
/// on a phone that is late.
final class FakeIOS: Sendable {
    enum Call: Hashable {
        case schedule(UUID)
        case cancel(UUID)
        case stop(UUID)
    }

    private struct Ring {
        let ring: ScheduledRing
        let next: Date?

        func isRinging(_ isRinging: Bool, next: Date?) -> Ring {
            Ring(ring: ScheduledRing(id: ring.id, schedule: ring.schedule, isRinging: isRinging), next: next)
        }
    }

    private struct State {
        var rings: [Ring] = []
        var calls: [Call] = []
        var isAllowed = true
        var room = Int.max
    }

    private let clock: TestClock
    private let state = Mutex(State())

    init(clock: TestClock) {
        self.clock = clock
    }

    // MARK: - What a test looks at

    var rings: [ScheduledRing] {
        state.withLock { $0.rings.map(\.ring) }
    }

    var schedules: Set<SystemRing.Schedule> {
        Set(rings.compactMap(\.schedule))
    }

    var ringing: Set<UUID> {
        Set(rings.filter(\.isRinging).map(\.id))
    }

    /// Everything the app changed, in order. Empties the list.
    func takeCalls() -> [Call] {
        state.withLock { state in
            defer { state.calls = [] }
            return state.calls
        }
    }

    // MARK: - What a test sets up

    func setAllowed(_ isAllowed: Bool) {
        state.withLock { $0.isAllowed = isAllowed }
    }

    func setRoom(for count: Int) {
        state.withLock { $0.room = count }
    }

    /// Something iOS already has, from before.
    func add(_ ring: ScheduledRing) {
        state.withLock { $0.rings.append(Ring(ring: ring, next: nil)) }
    }

    /// Starts what is due by now, and returns how many that were.
    @discardableResult
    func ring() -> Int {
        let now = clock.now
        return state.withLock { state in
            var count = 0
            for index in state.rings.indices {
                guard let next = state.rings[index].next, next <= now else { continue }
                count += 1
                let schedule = state.rings[index].ring.schedule
                // Only a repeating one has a next time.
                let isRepeating = if case .weekly = schedule { true } else { false }
                state.rings[index] = state.rings[index].isRinging(
                    true, next: isRepeating ? schedule?.firstRing(askedAt: next, calendar: clock.calendar) : nil
                )
            }
            return count
        }
    }

    // MARK: - What the app sees

    var client: AlarmKitClient {
        AlarmKitClient(
            authorizationState: { self.state.withLock { $0.isAllowed ? .authorized : .denied } },
            requestAuthorization: { self.state.withLock { $0.isAllowed ? .authorized : .denied } },
            rings: { self.rings },
            schedule: { ring in try self.schedule(ring) },
            cancel: { id in
                self.state.withLock { state in
                    state.calls.append(.cancel(id))
                    state.rings.removeAll { $0.ring.id == id }
                }
            },
            stop: { id in self.stop(id) }
        )
    }

    private func schedule(_ ring: SystemRing) throws {
        let next = ring.schedule.firstRing(askedAt: clock.now, calendar: clock.calendar)
        try state.withLock { state in
            guard state.rings.count < state.room else { throw AlarmManager.AlarmError.maximumLimitReached }
            #expect(!state.rings.contains { $0.ring.id == ring.id }, "iOS already has this ring")
            state.calls.append(.schedule(ring.id))
            state.rings.append(Ring(ring: ScheduledRing(id: ring.id, schedule: ring.schedule, isRinging: false), next: next))
        }
    }

    /// A ring that doesn't repeat is gone after it.
    private func stop(_ id: UUID) {
        state.withLock { state in
            state.calls.append(.stop(id))
            state.rings = state.rings.compactMap { ring in
                guard ring.ring.id == id else { return ring }
                return ring.next.map { ring.isRinging(false, next: $0) }
            }
        }
    }
}
