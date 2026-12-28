import Foundation

protocol AlarmRepositoryProtocol: Sendable {
    func fetchAll() async throws -> [Alarm]
    func fetch(id: UUID) async throws -> Alarm?
    func fetchAll(usingConfig id: UUID) async throws -> [Alarm]
    func save(_ alarm: Alarm) async throws
    func turnOn(id: UUID, at date: Date) async throws
    func turnOff(id: UUID) async throws
    func setQuiet(until date: Date, for id: UUID) async throws
    func delete(id: UUID) async throws
    func alarmsStream() async -> AsyncThrowingStream<[Alarm], Error>
}

struct AlarmRepository: AlarmRepositoryProtocol {
    private let local: LocalDataSourceProtocol

    init(local: LocalDataSourceProtocol = DataSourceContainer.shared.local) {
        self.local = local
    }

    func fetchAll() async throws -> [Alarm] {
        try await local.fetchAll(Alarm.self, sortedBy: .upBy, ascending: true)
    }

    func fetch(id: UUID) async throws -> Alarm? {
        try await local.fetchOne(Alarm.self, id: id)
    }

    func fetchAll(usingConfig id: UUID) async throws -> [Alarm] {
        try await local.fetchAll(
            Alarm.self,
            matching: Query([.equal(field: .configId, value: id)]),
            sortedBy: .upBy,
            ascending: true
        )
    }

    func save(_ alarm: Alarm) async throws {
        try await local.upsert(alarm)
    }

    /// Also ends the quiet, so turning an alarm off and on takes back "I'm Up".
    func turnOn(id: UUID, at date: Date) async throws {
        try await local.update(Alarm.self, id: id) { alarm in
            alarm.turnedOnAt = date
            alarm.quietUntil = nil
        }
    }

    func turnOff(id: UUID) async throws {
        try await local.update(Alarm.self, id: id) { $0.turnedOnAt = nil }
    }

    func setQuiet(until date: Date, for id: UUID) async throws {
        try await local.update(Alarm.self, id: id) { $0.quietUntil = date }
    }

    func delete(id: UUID) async throws {
        try await local.delete(Alarm.self, id: id)
    }

    func alarmsStream() async -> AsyncThrowingStream<[Alarm], Error> {
        await local.observeAll(Alarm.self, sortedBy: .upBy, ascending: true)
    }
}
