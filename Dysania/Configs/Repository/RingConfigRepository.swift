import Foundation

struct RingConfigRepository: Sendable {
    var fetchAll: @Sendable () async throws -> [RingConfig]
    var fetch: @Sendable (_ id: UUID) async throws -> RingConfig?
    /// Stored in one save with the alarms that use it, so they always agree.
    var saveUpdatingAlarms: @Sendable (_ config: RingConfig, _ alarms: [Alarm]) async throws -> Void
    /// Deletes the config and stores the alarms in the same save.
    var deleteUpdatingAlarms: @Sendable (_ id: UUID, _ alarms: [Alarm]) async throws -> Void
    var configsStream: @Sendable () async -> AsyncThrowingStream<[RingConfig], Error>
}

extension RingConfigRepository {
    static func live(local: LocalDataSource = DataSourceContainer.shared.local) -> Self {
        Self(
            fetchAll: {
                try await local.fetchAll(RingConfig.self, sortedBy: .name, ascending: true)
            },
            fetch: { id in
                try await local.fetchOne(RingConfig.self, id: id)
            },
            saveUpdatingAlarms: { config, alarms in
                try await local.upsertTogether([config] + alarms)
            },
            deleteUpdatingAlarms: { id, alarms in
                try await local.delete(RingConfig.self, id: id, storing: alarms)
            },
            configsStream: {
                local.observeAll(RingConfig.self, sortedBy: .name, ascending: true)
            }
        )
    }
}

extension RingConfigRepository {
    /// `nil` when there's nothing to follow: it's custom, or the config is gone.
    func rings(of plan: RingPlan) async throws -> [Int]? {
        switch plan {
        case let .severity(severity): severity.rings
        case let .config(id): try await fetch(id)?.rings
        case .custom: nil
        }
    }
}
