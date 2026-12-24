import AlarmKit
import Foundation
import SwiftUI

enum AlarmServiceError: Error {
    /// Nothing changed.
    case notSaved
    /// Nothing changed, because the alarm is part of the way through its rings.
    /// For a config, one of the alarms that use it is.
    case active
    /// The change is stored, but iOS has no room for all of its rings.
    case tooManyRings
    /// The change is stored, but iOS may still have the old rings.
    case notScheduled
}

protocol AlarmServiceProtocol: Actor {
    nonisolated var isAllowed: Bool { get }
    /// iOS only asks the first time. After that this returns the earlier answer.
    func requestPermission() async throws -> Bool

    func save(_ alarm: Alarm) async throws(AlarmServiceError)
    func turnOn(id: UUID) async throws(AlarmServiceError)
    func turnOff(id: UUID) async throws(AlarmServiceError)
    /// Keeps the rest of this wake-up's rings from going off.
    func markUp(id: UUID) async throws(AlarmServiceError)
    func delete(id: UUID) async throws(AlarmServiceError)
    /// Ends everything that's ringing now. Rings that are still to come stay.
    func stopRinging() async throws(AlarmServiceError)
    /// "I'm Up" on a ring. Ends it, and lets the app know through `ringAnswers`.
    func answerRing() async throws(AlarmServiceError)
    /// A value each time a ring is answered, also for one that opened the app.
    func ringAnswers() -> AsyncStream<Void>

    /// Changes the alarms that use the config too.
    func save(_ config: RingConfig) async throws(AlarmServiceError)
    /// Alarms that use the config keep their rings, as custom ones.
    func deleteConfig(id: UUID) async throws(AlarmServiceError)

    func sync() async throws(AlarmServiceError)
}

/// Stores alarms and makes them ring. The stored alarms are the source of truth
/// and iOS holds a copy, so there is no "schedule" or "cancel": `sync()` makes
/// iOS match what is stored, whatever changed.
actor AlarmService: AlarmServiceProtocol {
    /// As plain numbers. iOS draws the alert, and there `.accentColor` is blue.
    private static let tint = Color(Color(.accent).resolve(in: EnvironmentValues()))

    private let alarmRepository: AlarmRepositoryProtocol
    private let configRepository: RingConfigRepositoryProtocol
    private var lastSync: Task<Void, Error>?
    private var answerWatcher: AsyncStream<Void>.Continuation?
    /// The answer can come before the app is there to hear it.
    private var hasMissedAnswer = false

    init(
        alarmRepository: AlarmRepositoryProtocol = AlarmRepository(),
        configRepository: RingConfigRepositoryProtocol = RingConfigRepository()
    ) {
        self.alarmRepository = alarmRepository
        self.configRepository = configRepository
    }

    nonisolated var isAllowed: Bool {
        AlarmManager.shared.authorizationState == .authorized
    }

    func requestPermission() async throws -> Bool {
        try await AlarmManager.shared.requestAuthorization() == .authorized
    }

    // MARK: - Changes

    func save(_ alarm: Alarm) async throws(AlarmServiceError) {
        try await store {
            try await self.refuseIfActive(id: alarm.id)
            try await self.alarmRepository.save(alarm)
        }
    }

    func turnOn(id: UUID) async throws(AlarmServiceError) {
        try await store { try await self.alarmRepository.turnOn(id: id, at: .now) }
    }

    func turnOff(id: UUID) async throws(AlarmServiceError) {
        try await store {
            try await self.refuseIfActive(id: id)
            try await self.alarmRepository.turnOff(id: id)
        }
    }

    func markUp(id: UUID) async throws(AlarmServiceError) {
        try await store {
            // Without a wake-up it's already over, and the next time to be up by
            // is another day's. That one should still ring.
            let now = Date.now
            guard let alarm = try await self.alarmRepository.fetch(id: id),
                  alarm.wakeUp(at: now) != nil,
                  let upBy = alarm.nextUpBy(after: now) else { return }
            if alarm.weekdays.isEmpty {
                try await self.alarmRepository.turnOff(id: id)
            } else {
                try await self.alarmRepository.setQuiet(until: upBy, for: id)
            }
        }
    }

    func delete(id: UUID) async throws(AlarmServiceError) {
        try await store {
            try await self.refuseIfActive(id: id)
            try await self.alarmRepository.delete(id: id)
        }
    }

    /// Sleeping through a ring until the next one leaves both ringing, and iOS
    /// only shows a Stop button for the newest.
    func stopRinging() async throws(AlarmServiceError) {
        do {
            for ringing in try AlarmManager.shared.alarms where ringing.state == .alerting {
                try AlarmManager.shared.stop(id: ringing.id)
            }
        } catch {
            throw .notScheduled
        }
        try await sync()
    }

    func answerRing() async throws(AlarmServiceError) {
        if let answerWatcher, case .enqueued = answerWatcher.yield() {
            hasMissedAnswer = false
        } else {
            hasMissedAnswer = true
        }
        try await stopRinging()
    }

    func ringAnswers() -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self)
        answerWatcher = continuation
        if hasMissedAnswer {
            hasMissedAnswer = false
            continuation.yield()
        }
        return stream
    }

    func save(_ config: RingConfig) async throws(AlarmServiceError) {
        try await store {
            var alarms = try await self.alarmRepository.fetchAll(usingConfig: config.id)
            try self.refuseIfActive(alarms)
            for index in alarms.indices {
                alarms[index].rings = config.rings
            }
            try await self.configRepository.save(config, updating: alarms)
        }
    }

    func deleteConfig(id: UUID) async throws(AlarmServiceError) {
        try await store {
            var alarms = try await self.alarmRepository.fetchAll(usingConfig: id)
            try self.refuseIfActive(alarms)
            for index in alarms.indices {
                alarms[index].plan = .custom
            }
            try await self.configRepository.delete(id: id, updating: alarms)
        }
    }

    private func store(_ change: () async throws -> Void) async throws(AlarmServiceError) {
        do {
            try await change()
        } catch let error as AlarmServiceError {
            throw error
        } catch {
            throw .notSaved
        }
        try await sync()
    }

    /// Here and not only on the screens, so an editor that was open before the
    /// first ring isn't a way out either.
    private func refuseIfActive(_ alarms: [Alarm]) throws {
        if alarms.contains(where: { $0.isActive(at: .now) }) {
            throw AlarmServiceError.active
        }
    }

    private func refuseIfActive(id: UUID) async throws {
        if let alarm = try await alarmRepository.fetch(id: id) {
            try refuseIfActive([alarm])
        }
    }

    // MARK: - Sync

    /// Runs one at a time, so an older sync can't overwrite a newer one.
    func sync() async throws(AlarmServiceError) {
        let previous = lastSync
        let current = Task {
            _ = await previous?.result
            try await matchStoredAlarms()
        }
        lastSync = current
        do {
            try await current.value
        } catch AlarmManager.AlarmError.maximumLimitReached {
            throw .tooManyRings
        } catch {
            throw .notScheduled
        }
    }

    private func matchStoredAlarms() async throws {
        guard isAllowed else { return }
        let manager = AlarmManager.shared
        let alarms = try await alarmRepository.fetchAll()
        let now = Date.now

        // What's ringing right now only stops if its alarm was turned off,
        // changed or deleted, or the user is up.
        let mayRing = Set(alarms.filter { $0.turnedOnAt != nil && !$0.isQuiet(at: now) }.flatMap(\.systemRingIds))
        for ringing in try manager.alarms where ringing.state == .alerting && !mayRing.contains(ringing.id) {
            try manager.stop(id: ringing.id)
        }

        let wanted = alarms.flatMap { $0.systemRings(at: now) }
        let wantedSchedules = Dictionary(uniqueKeysWithValues: wanted.map { ($0.id, $0.schedule) })
        var settled: Set<UUID> = []
        for existing in try manager.alarms {
            if existing.state == .alerting || wantedSchedules[existing.id]?.matches(existing.schedule) == true {
                settled.insert(existing.id)
            } else {
                try manager.cancel(id: existing.id)
            }
        }

        for ring in wanted where !ring.isDue && !settled.contains(ring.id) {
            _ = try await manager.schedule(id: ring.id, configuration: Self.configuration(for: ring))
        }
    }

    private static func configuration(for ring: SystemRing) -> AlarmManager.AlarmConfiguration<RingMetadata> {
        let alert = AlarmPresentation.Alert(
            title: "\(ring.title)",
            secondaryButton: AlarmButton(text: "I'm Up", textColor: .white, systemImageName: "sun.max.fill"),
            secondaryButtonBehavior: .custom
        )
        return .alarm(
            schedule: ring.schedule.systemSchedule,
            attributes: AlarmAttributes(presentation: AlarmPresentation(alert: alert), tintColor: tint),
            stopIntent: RingStoppedIntent(),
            secondaryIntent: OpenWakeUpIntent()
        )
    }
}

/// AlarmKit wants a type here even when there's nothing to add.
private struct RingMetadata: AlarmMetadata {}

private extension SystemRing.Schedule {
    var systemSchedule: AlarmKit.Alarm.Schedule {
        switch self {
        case let .once(time):
            .relative(.init(time: time.systemTime))
        case let .weekly(time, days):
            .relative(.init(time: time.systemTime, repeats: .weekly(days.map(\.systemDay))))
        case let .on(date):
            .fixed(date)
        }
    }

    /// iOS may hand the days back in another order.
    func matches(_ schedule: AlarmKit.Alarm.Schedule?) -> Bool {
        if case let .weekly(time, days) = self,
           case let .relative(relative) = schedule,
           case let .weekly(systemDays) = relative.repeats
        {
            return relative.time == time.systemTime && Set(systemDays) == Set(days.map(\.systemDay))
        }
        return schedule == systemSchedule
    }
}

private extension ClockTime {
    var systemTime: AlarmKit.Alarm.Schedule.Relative.Time {
        .init(hour: hour, minute: minute)
    }
}

private extension Weekday {
    var systemDay: Locale.Weekday {
        switch self {
        case .sunday: .sunday
        case .monday: .monday
        case .tuesday: .tuesday
        case .wednesday: .wednesday
        case .thursday: .thursday
        case .friday: .friday
        case .saturday: .saturday
        }
    }
}
