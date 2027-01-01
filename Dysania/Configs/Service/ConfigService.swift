import Foundation

/// Changes the configs. The alarms that use one ring the way it says, so they change in
/// the same save, and then iOS is made to match through the alarm service.
///
/// It fails the way the alarm service does, because what can go wrong is the same.
struct ConfigService: Sendable {
    /// Changes the alarms that use the config too.
    var save: @Sendable (_ config: RingConfig) async throws(AlarmServiceError) -> Void
    /// Alarms that use the config keep their rings, as custom ones.
    var delete: @Sendable (_ id: UUID) async throws(AlarmServiceError) -> Void
    /// Takes a built-in one off the list. Alarms that use it keep their rings.
    var removeStandard: @Sendable (_ severity: Severity) async throws(AlarmServiceError) -> Void
    /// A built-in one was changed, so it becomes the user's own config. Alarms that used
    /// it use the config, with its rings.
    var replaceStandard: @Sendable (_ severity: Severity, _ config: RingConfig) async throws(AlarmServiceError) -> Void

    /// Configs that changed somewhere else, for alarms that still ring the old way.
    /// None while someone is being woken up: the question can wait.
    var ringUpdates: @Sendable () async throws -> [RingUpdate]
    /// The alarms that were behind get the rings their config has now.
    var takeRingUpdate: @Sendable (_ plan: RingPlan) async throws(AlarmServiceError) -> Void
    /// The alarms that were behind keep their rings, as custom ones.
    var keepFormerRings: @Sendable (_ plan: RingPlan) async throws(AlarmServiceError) -> Void
}

extension ConfigService {
    /// Only for `DependencyContainer`, which hands it the one alarm service. With another,
    /// two of them would change what iOS has at the same time.
    static func live(
        alarms: AlarmService,
        alarmRepository: AlarmRepository = .live(),
        configRepository: RingConfigRepository = .live(),
        standardRepository: StandardConfigsRepository = .live(),
        time: TimeClient = .live()
    ) -> Self {
        let service = LiveConfigService(
            alarms: alarms,
            alarmRepository: alarmRepository,
            configRepository: configRepository,
            standardRepository: standardRepository,
            time: time
        )
        return Self(
            save: { config async throws(AlarmServiceError) in try await service.save(config) },
            delete: { id async throws(AlarmServiceError) in try await service.delete(id: id) },
            removeStandard: { severity async throws(AlarmServiceError) in try await service.removeStandard(severity) },
            replaceStandard: { severity, config async throws(AlarmServiceError) in
                try await service.replaceStandard(severity, with: config)
            },
            ringUpdates: { try await service.ringUpdates() },
            takeRingUpdate: { plan async throws(AlarmServiceError) in try await service.takeRingUpdate(plan) },
            keepFormerRings: { plan async throws(AlarmServiceError) in try await service.keepFormerRings(plan) }
        )
    }
}

private actor LiveConfigService {
    private let alarms: AlarmService
    private let alarmRepository: AlarmRepository
    private let configRepository: RingConfigRepository
    private let standardRepository: StandardConfigsRepository
    private let time: TimeClient

    init(
        alarms: AlarmService,
        alarmRepository: AlarmRepository,
        configRepository: RingConfigRepository,
        standardRepository: StandardConfigsRepository,
        time: TimeClient
    ) {
        self.alarms = alarms
        self.alarmRepository = alarmRepository
        self.configRepository = configRepository
        self.standardRepository = standardRepository
        self.time = time
    }

    // MARK: - Configs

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

    func delete(id: UUID) async throws(AlarmServiceError) {
        try await store {
            var alarms = try await self.alarmRepository.fetchAllUsingConfig(id)
            try self.refuseIfActive(alarms)
            for index in alarms.indices {
                alarms[index].plan = .custom
            }
            try await self.configRepository.deleteUpdatingAlarms(id, alarms)
        }
    }

    func removeStandard(_ severity: Severity) async throws(AlarmServiceError) {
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

    func replaceStandard(_ severity: Severity, with config: RingConfig) async throws(AlarmServiceError) {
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

    // MARK: - Configs that changed somewhere else

    func ringUpdates() async throws -> [RingUpdate] {
        guard try await !alarms.isWakingSomeoneUp() else { return [] }
        return try await alarmRepository.fetchAll().ringUpdates(configs: configRepository.fetchAll())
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
            guard let rings = try await self.configRepository.rings(of: plan) else { return }
            var alarms = try await self.alarmRepository.fetchAll().behind(plan, rings: rings)
            try self.refuseIfActive(alarms)
            for index in alarms.indices {
                change(&alarms[index], rings)
            }
            try await self.alarmRepository.saveTogether(alarms)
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
        try await alarms.sync()
    }

    /// Here and not only on the screens, so an editor that was open before the
    /// first ring isn't a way out either.
    private func refuseIfActive(_ alarms: [Alarm]) throws {
        if alarms.contains(where: { $0.isActive(at: time.now(), calendar: time.calendar()) }) {
            throw AlarmServiceError.active
        }
    }
}
