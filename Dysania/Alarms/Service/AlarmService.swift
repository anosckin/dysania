import AlarmKit
import Foundation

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

/// What "I'm Up" did, for alarms that have started ringing.
enum GettingUp: Equatable, Sendable {
    /// Nothing yet. The puzzles are on, and solving them is what ends the rings.
    case puzzles
    /// The puzzles are off, so the rings are too.
    case ended
}

/// Stores alarms and makes them ring. The stored alarms are the source of truth
/// and iOS holds a copy, so there is no "schedule" or "cancel": `sync()` makes
/// iOS match what is stored, whatever changed.
struct AlarmService: Sendable {
    var isAllowed: @Sendable () -> Bool
    /// iOS only asks the first time. After that this returns the earlier answer.
    var requestPermission: @Sendable () async throws -> Bool

    var saveAlarm: @Sendable (_ alarm: Alarm) async throws(AlarmServiceError) -> Void
    /// Without the editor, like through Siri. It's on, with the rings that new alarms start with.
    var addAlarm: @Sendable (_ upBy: ClockTime, _ name: String, _ weekdays: Set<Weekday>) async throws(AlarmServiceError) -> Alarm
    var turnOn: @Sendable (_ id: UUID) async throws(AlarmServiceError) -> Void
    var turnOff: @Sendable (_ id: UUID) async throws(AlarmServiceError) -> Void
    /// Up before it rang. Keeps this alarm's rings from going off, and no others.
    var markUp: @Sendable (_ id: UUID) async throws(AlarmServiceError) -> Void
    /// Keeps a repeating alarm's next rings from going off, and no others. Only
    /// before the first of them: after that it throws `active`.
    var skipNext: @Sendable (_ id: UUID) async throws(AlarmServiceError) -> Void
    /// Takes that back. Throws `active` once the first skipped ring would have gone off.
    var unskip: @Sendable (_ id: UUID) async throws(AlarmServiceError) -> Void
    /// "I'm Up" once an alarm has rung. With the puzzles off, that's all it takes.
    var getUp: @Sendable () async throws(AlarmServiceError) -> GettingUp
    /// The puzzles are solved. Ends every alarm that has started, also what's ringing
    /// now, and no others. Returns when the next ring is.
    var endWakeUps: @Sendable () async throws(AlarmServiceError) -> Date?
    var delete: @Sendable (_ id: UUID) async throws(AlarmServiceError) -> Void
    /// Ends everything that's ringing now. Rings that are still to come stay.
    var stopRinging: @Sendable () async throws(AlarmServiceError) -> Void
    /// An alarm has started, and more of its rings are to come.
    var hasRingsLeft: @Sendable () async throws -> Bool
    /// "I'm Up" on a ring. Ends it, and lets the app know through `ringAnswers`.
    var answerRing: @Sendable () async throws(AlarmServiceError) -> Void
    /// A value each time a ring is answered, also for one that opened the app.
    var ringAnswers: @Sendable () async -> AsyncStream<Void>

    /// Configs that changed somewhere else, for alarms that still ring the old way.
    /// None while someone is being woken up: the question can wait.
    var ringUpdates: @Sendable () async throws -> [RingUpdate]
    /// The alarms that were behind get the rings their config has now.
    var takeRingUpdate: @Sendable (_ plan: RingPlan) async throws(AlarmServiceError) -> Void
    /// The alarms that were behind keep their rings, as custom ones.
    var keepFormerRings: @Sendable (_ plan: RingPlan) async throws(AlarmServiceError) -> Void

    /// Changes the alarms that use the config too.
    var saveConfig: @Sendable (_ config: RingConfig) async throws(AlarmServiceError) -> Void
    /// Alarms that use the config keep their rings, as custom ones.
    var deleteConfig: @Sendable (_ id: UUID) async throws(AlarmServiceError) -> Void
    /// Takes a built-in one off the list. Alarms that use it keep their rings.
    var removeStandardConfig: @Sendable (_ severity: Severity) async throws(AlarmServiceError) -> Void
    /// A built-in one was changed, so it becomes the user's own config. Alarms that used
    /// it use the config, with its rings.
    var replaceStandardConfig: @Sendable (_ severity: Severity, _ config: RingConfig) async throws(AlarmServiceError) -> Void

    var sync: @Sendable () async throws(AlarmServiceError) -> Void
}

extension AlarmService {
    /// Only for `DependencyContainer`. With two of them, both would change what
    /// iOS has at the same time.
    static func live(
        alarmRepository: AlarmRepository = .live(),
        configRepository: RingConfigRepository = .live(),
        standardRepository: StandardConfigsRepository = .live(),
        puzzleRepository: PuzzleSettingsRepository = .live(),
        alarmKit: AlarmKitClient = .live(),
        time: TimeClient = .live()
    ) -> Self {
        let service = LiveAlarmService(
            alarmRepository: alarmRepository,
            configRepository: configRepository,
            standardRepository: standardRepository,
            puzzleRepository: puzzleRepository,
            alarmKit: alarmKit,
            time: time
        )
        return Self(
            isAllowed: { service.isAllowed },
            requestPermission: { try await service.requestPermission() },
            saveAlarm: { alarm async throws(AlarmServiceError) in try await service.save(alarm) },
            addAlarm: { upBy, name, weekdays async throws(AlarmServiceError) in
                try await service.add(upBy: upBy, name: name, weekdays: weekdays)
            },
            turnOn: { id async throws(AlarmServiceError) in try await service.turnOn(id: id) },
            turnOff: { id async throws(AlarmServiceError) in try await service.turnOff(id: id) },
            markUp: { id async throws(AlarmServiceError) in try await service.markUp(id: id) },
            skipNext: { id async throws(AlarmServiceError) in try await service.skipNext(id: id) },
            unskip: { id async throws(AlarmServiceError) in try await service.unskip(id: id) },
            getUp: { () async throws(AlarmServiceError) in try await service.getUp() },
            endWakeUps: { () async throws(AlarmServiceError) in try await service.endWakeUps() },
            delete: { id async throws(AlarmServiceError) in try await service.delete(id: id) },
            stopRinging: { () async throws(AlarmServiceError) in try await service.stopRinging() },
            hasRingsLeft: { try await service.hasRingsLeft() },
            answerRing: { () async throws(AlarmServiceError) in try await service.answerRing() },
            ringAnswers: { await service.ringAnswers() },
            ringUpdates: { try await service.ringUpdates() },
            takeRingUpdate: { plan async throws(AlarmServiceError) in try await service.takeRingUpdate(plan) },
            keepFormerRings: { plan async throws(AlarmServiceError) in try await service.keepFormerRings(plan) },
            saveConfig: { config async throws(AlarmServiceError) in try await service.save(config) },
            deleteConfig: { id async throws(AlarmServiceError) in try await service.deleteConfig(id: id) },
            removeStandardConfig: { severity async throws(AlarmServiceError) in try await service.removeStandardConfig(severity) },
            replaceStandardConfig: { severity, config async throws(AlarmServiceError) in
                try await service.replaceStandardConfig(severity, with: config)
            },
            sync: { () async throws(AlarmServiceError) in try await service.sync() }
        )
    }
}

private actor LiveAlarmService {
    private let alarmRepository: AlarmRepository
    private let configRepository: RingConfigRepository
    private let standardRepository: StandardConfigsRepository
    private let puzzleRepository: PuzzleSettingsRepository
    private let alarmKit: AlarmKitClient
    private let time: TimeClient
    private var lastSync: Task<Void, Error>?
    private var answerWatcher: AsyncStream<Void>.Continuation?
    /// The answer can come before the app is there to hear it.
    private var hasMissedAnswer = false

    init(
        alarmRepository: AlarmRepository,
        configRepository: RingConfigRepository,
        standardRepository: StandardConfigsRepository,
        puzzleRepository: PuzzleSettingsRepository,
        alarmKit: AlarmKitClient,
        time: TimeClient
    ) {
        self.alarmRepository = alarmRepository
        self.configRepository = configRepository
        self.standardRepository = standardRepository
        self.puzzleRepository = puzzleRepository
        self.alarmKit = alarmKit
        self.time = time
    }

    nonisolated var isAllowed: Bool {
        alarmKit.authorizationState() == .authorized
    }

    func requestPermission() async throws -> Bool {
        try await alarmKit.requestAuthorization() == .authorized
    }

    // MARK: - Changes

    func save(_ alarm: Alarm) async throws(AlarmServiceError) {
        try await store {
            try await self.refuseIfActive(id: alarm.id)
            try await self.alarmRepository.save(alarm)
        }
    }

    func add(upBy: ClockTime, name: String, weekdays: Set<Weekday>) async throws(AlarmServiceError) -> Alarm {
        var alarm = Alarm(
            id: UUID(), name: name, upBy: upBy, weekdays: weekdays, plan: .severity(.standard), rings: Severity.standard.rings,
            turnedOnAt: time.now(), quietUntil: nil
        )
        try await store {
            let plan = try await self.standardRepository.fetch().newAlarmPlan(among: self.configRepository.fetchAll())
            if let rings = try await self.rings(of: plan) {
                alarm.plan = plan
                alarm.rings = rings
            }
            try await self.alarmRepository.save(alarm)
        }
        return alarm
    }

    func turnOn(id: UUID) async throws(AlarmServiceError) {
        try await store { try await self.alarmRepository.turnOn(id, self.time.now()) }
    }

    func turnOff(id: UUID) async throws(AlarmServiceError) {
        try await store {
            try await self.refuseIfActive(id: id)
            try await self.alarmRepository.turnOff(id)
        }
    }

    func markUp(id: UUID) async throws(AlarmServiceError) {
        try await store {
            // Without a wake-up it's already over, and the next time to be up by
            // is another day's. That one should still ring.
            let now = self.time.now()
            let calendar = self.time.calendar()
            guard let alarm = try await self.alarmRepository.fetch(id),
                  alarm.wakeUp(at: now, calendar: calendar) != nil,
                  let upBy = alarm.nextUpBy(after: now, calendar: calendar) else { return }
            if alarm.weekdays.isEmpty {
                try await self.alarmRepository.turnOff(id)
            } else {
                try await self.alarmRepository.setQuietUntil(upBy, id)
            }
        }
    }

    func skipNext(id: UUID) async throws(AlarmServiceError) {
        try await store {
            let now = self.time.now()
            let calendar = self.time.calendar()
            guard let alarm = try await self.alarmRepository.fetch(id) else { return }
            guard let upBy = alarm.skippableUpBy(at: now, calendar: calendar) else {
                // Anything else has nothing to skip: it's off, quiet already or rings once.
                if alarm.isActive(at: now, calendar: calendar) { throw AlarmServiceError.active }
                return
            }
            try await self.alarmRepository.setQuietUntil(upBy, id)
        }
    }

    func unskip(id: UUID) async throws(AlarmServiceError) {
        try await store {
            let now = self.time.now()
            guard let alarm = try await self.alarmRepository.fetch(id), alarm.isQuiet(at: now) else { return }
            guard alarm.skippedUpBy(at: now, calendar: self.time.calendar()) != nil else { throw AlarmServiceError.active }
            try await self.alarmRepository.setQuietUntil(nil, id)
        }
    }

    func getUp() async throws(AlarmServiceError) -> GettingUp {
        guard await arePuzzlesOff() else { return .puzzles }
        _ = try await endWakeUps()
        return .ended
    }

    private func arePuzzlesOff() async -> Bool {
        do {
            return try await !puzzleRepository.fetch().isOn
        } catch {
            // Can't tell, so it takes the puzzles. They say what's wrong and leave the rings
            // on. Nobody gets out of them because of a database that can't be read.
            return false
        }
    }

    func endWakeUps() async throws(AlarmServiceError) -> Date? {
        let now = time.now()
        let calendar = time.calendar()
        var alarms: [Alarm] = []
        try await allowingTooManyRings { () async throws(AlarmServiceError) in
            try await self.store {
                alarms = try await self.alarmRepository.fetchAll()
                let ended = alarms.ended(at: now, calendar: calendar)
                try await self.alarmRepository.saveTogether(ended)
                alarms = alarms.map { alarm in ended.first { $0.id == alarm.id } ?? alarm }
            }
        }
        // The last ring can go off while the puzzles are being solved. Its alarm is over
        // by then, so nothing above stops it.
        try await allowingTooManyRings { () async throws(AlarmServiceError) in
            try await self.stopRinging()
        }
        return alarms.compactMap { $0.nextRing(after: now, calendar: calendar) }.min()
    }

    /// iOS has no room for a ring of another day. The ones to end are off all the same,
    /// and opening the app tells about the others.
    private func allowingTooManyRings(
        _ change: () async throws(AlarmServiceError) -> Void
    ) async throws(AlarmServiceError) {
        do throws(AlarmServiceError) {
            try await change()
        } catch {
            guard error == .tooManyRings else { throw error }
        }
    }

    func delete(id: UUID) async throws(AlarmServiceError) {
        try await store {
            try await self.refuseIfActive(id: id)
            try await self.alarmRepository.delete(id)
        }
    }

    /// Sleeping through a ring until the next one leaves both ringing, and iOS
    /// only shows a Stop button for the newest.
    func stopRinging() async throws(AlarmServiceError) {
        do {
            for ringing in try alarmKit.rings() where ringing.isRinging {
                try alarmKit.stop(ringing.id)
            }
        } catch {
            throw .notScheduled
        }
        try await sync()
    }

    func hasRingsLeft() async throws -> Bool {
        try await alarmRepository.fetchAll().contains { $0.isActive(at: time.now(), calendar: time.calendar()) }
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

    // MARK: - Configs

    func ringUpdates() async throws -> [RingUpdate] {
        let alarms = try await alarmRepository.fetchAll()
        guard try !isWakingSomeoneUp(alarms) else { return [] }
        return try await alarms.ringUpdates(configs: configRepository.fetchAll())
    }

    private func isWakingSomeoneUp(_ alarms: [Alarm]) throws -> Bool {
        if alarms.contains(where: { $0.isActive(at: time.now(), calendar: time.calendar()) }) { return true }
        // The last ring can still be going when its alarm is over.
        return try isAllowed && alarmKit.rings().contains(where: \.isRinging)
    }

    func takeRingUpdate(_ plan: RingPlan) async throws(AlarmServiceError) {
        try await changeAlarmsBehind(plan) { alarm, rings in alarm.rings = rings }
    }

    func keepFormerRings(_ plan: RingPlan) async throws(AlarmServiceError) {
        try await changeAlarmsBehind(plan) { alarm, _ in alarm.plan = .custom }
    }

    private func changeAlarmsBehind(
        _ plan: RingPlan,
        _ change: @Sendable (inout Alarm, _ rings: [Int]) -> Void
    ) async throws(AlarmServiceError) {
        try await store {
            guard let rings = try await self.rings(of: plan) else { return }
            var alarms = try await self.alarmRepository.fetchAll().behind(plan, rings: rings)
            try self.refuseIfActive(alarms)
            for index in alarms.indices {
                change(&alarms[index], rings)
            }
            try await self.alarmRepository.saveTogether(alarms)
        }
    }

    /// `nil` when there's nothing to follow: it's custom, or the config is gone.
    private func rings(of plan: RingPlan) async throws -> [Int]? {
        switch plan {
        case let .severity(severity): severity.rings
        case let .config(id): try await configRepository.fetch(id)?.rings
        case .custom: nil
        }
    }

    func save(_ config: RingConfig) async throws(AlarmServiceError) {
        try await store {
            var alarms = try await self.alarmRepository.fetchAllUsingConfig(config.id)
            try self.refuseIfActive(alarms)
            for index in alarms.indices {
                alarms[index].rings = config.rings
            }
            try await self.configRepository.saveUpdatingAlarms(config, alarms)
        }
    }

    func deleteConfig(id: UUID) async throws(AlarmServiceError) {
        try await store {
            var alarms = try await self.alarmRepository.fetchAllUsingConfig(id)
            try self.refuseIfActive(alarms)
            for index in alarms.indices {
                alarms[index].plan = .custom
            }
            try await self.configRepository.deleteUpdatingAlarms(id, alarms)
        }
    }

    func removeStandardConfig(_ severity: Severity) async throws(AlarmServiceError) {
        try await store {
            guard severity.canBeRemoved else { return }
            var alarms = try await self.alarmRepository.fetchAll().filter { $0.plan == .severity(severity) }
            try self.refuseIfActive(alarms)
            for index in alarms.indices {
                alarms[index].plan = .custom
            }
            try await self.standardRepository.removeUpdatingAlarms(severity, alarms)
        }
    }

    func replaceStandardConfig(_ severity: Severity, with config: RingConfig) async throws(AlarmServiceError) {
        try await store {
            // Standard always stays as it is.
            guard severity.canBeRemoved else { throw AlarmServiceError.notSaved }
            var alarms = try await self.alarmRepository.fetchAll().filter { $0.plan == .severity(severity) }
            try self.refuseIfActive(alarms)
            for index in alarms.indices {
                alarms[index].plan = .config(id: config.id)
                alarms[index].rings = config.rings
            }
            try await self.standardRepository.replaceUpdatingAlarms(severity, config, alarms)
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
        if alarms.contains(where: { $0.isActive(at: time.now(), calendar: time.calendar()) }) {
            throw AlarmServiceError.active
        }
    }

    private func refuseIfActive(id: UUID) async throws {
        if let alarm = try await alarmRepository.fetch(id) {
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
        let now = time.now()
        let calendar = time.calendar()
        let alarms = try await alarmRepository.fetchAll()
        guard isAllowed else { return }

        // What's ringing right now only stops if its alarm was turned off,
        // changed or deleted, or the user is up.
        let mayRing = Set(alarms.filter { $0.turnedOnAt != nil && !$0.isQuiet(at: now) }.flatMap(\.systemRingIds))
        for ringing in try alarmKit.rings() where ringing.isRinging && !mayRing.contains(ringing.id) {
            try alarmKit.stop(ringing.id)
        }

        let wanted = alarms.flatMap { $0.systemRings(at: now, calendar: calendar) }
        let wantedSchedules = Dictionary(uniqueKeysWithValues: wanted.map { ($0.id, $0.schedule) })
        var settled: Set<UUID> = []
        for existing in try alarmKit.rings() {
            // Checked for `nil`, because a ring that isn't wanted has no schedule here either.
            let isAsWanted = existing.schedule != nil && existing.schedule == wantedSchedules[existing.id]
            let isLate = mayRing.contains(existing.id) && existing.isDue(at: now)
            if existing.isRinging || isAsWanted || isLate {
                settled.insert(existing.id)
            } else {
                try alarmKit.cancel(existing.id)
            }
        }

        // The ones that bring back a quiet ring next week come last. If iOS has no room for
        // everything, there's time to try those again, and tomorrow's rings are there.
        let missing = wanted.filter { !$0.isDue && !settled.contains($0.id) }
        for ring in missing.filter({ !$0.isComeback }) + missing.filter(\.isComeback) {
            try await alarmKit.schedule(ring)
        }
    }
}
