import Foundation

protocol RingConfigRepositoryProtocol: Sendable {
    func fetchAll() async throws -> [RingConfig]
    func fetch(id: UUID) async throws -> RingConfig?
    /// Stored in one save with the alarms that use it, so they always agree.
    func save(_ config: RingConfig, updating alarms: [Alarm]) async throws
    func delete(id: UUID, updating alarms: [Alarm]) async throws
    func configsStream() async -> AsyncThrowingStream<[RingConfig], Error>
}

struct RingConfigRepository: RingConfigRepositoryProtocol {
    private let local: LocalDataSourceProtocol

    init(local: LocalDataSourceProtocol = DataSourceContainer.shared.local) {
        self.local = local
    }

    func fetchAll() async throws -> [RingConfig] {
        try await local.fetchAll(RingConfig.self, sortedBy: .name, ascending: true)
    }

    func fetch(id: UUID) async throws -> RingConfig? {
        try await local.fetchOne(RingConfig.self, id: id)
    }

    func save(_ config: RingConfig, updating alarms: [Alarm]) async throws {
        try await local.upsertTogether([config] + alarms)
    }

    func delete(id: UUID, updating alarms: [Alarm]) async throws {
        try await local.delete(RingConfig.self, id: id, storing: alarms)
    }

    func configsStream() async -> AsyncThrowingStream<[RingConfig], Error> {
        await local.observeAll(RingConfig.self, sortedBy: .name, ascending: true)
    }
}
