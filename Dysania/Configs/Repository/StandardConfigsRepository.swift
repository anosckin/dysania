import Foundation

struct StandardConfigsRepository: Sendable {
    var fetch: @Sendable () async throws -> StandardConfigs
    /// Stored in one save with the alarms that used it, so they always agree.
    var removeUpdatingAlarms: @Sendable (_ severity: Severity, _ alarms: [Alarm]) async throws -> Void
    /// The built-in one goes and the config that takes its place is stored, in one save
    /// with the alarms.
    var replaceUpdatingAlarms: @Sendable (_ severity: Severity, _ config: RingConfig, _ alarms: [Alarm]) async throws -> Void
    var setNewAlarmPlan: @Sendable (_ plan: RingPlan) async throws -> Void
    var standardsStream: @Sendable () async -> AsyncThrowingStream<StandardConfigs, Error>
}

extension StandardConfigsRepository {
    static func live(local: LocalDataSource = DataSourceContainer.shared.local) -> Self {
        Self(
            fetch: {
                try await local.fetchSingleton(StandardConfigs.self)
            },
            removeUpdatingAlarms: { severity, alarms in
                try await local.updateSingleton(StandardConfigs.self, storing: alarms) { standards in
                    guard severity.canBeRemoved else { return }
                    standards.removed.insert(severity)
                    if standards.pickedForNewAlarms == .severity(severity) {
                        standards.pickedForNewAlarms = .severity(.standard)
                    }
                }
            },
            replaceUpdatingAlarms: { severity, config, alarms in
                try await local.updateSingleton(StandardConfigs.self, storing: [config] + alarms) { standards in
                    guard severity.canBeRemoved else { return }
                    standards.removed.insert(severity)
                    // New alarms follow it, like the alarms that used it.
                    if standards.pickedForNewAlarms == .severity(severity) {
                        standards.pickedForNewAlarms = .config(id: config.id)
                    }
                }
            },
            setNewAlarmPlan: { plan in
                try await local.updateSingleton(StandardConfigs.self) { $0.pickedForNewAlarms = plan }
            },
            standardsStream: {
                local.observeSingleton(StandardConfigs.self)
            }
        )
    }
}
