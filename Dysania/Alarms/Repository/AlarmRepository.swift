import Foundation

struct AlarmRepository: Sendable {
    var fetchAll: @Sendable () async throws -> [Alarm]
    var fetch: @Sendable (_ id: UUID) async throws -> Alarm?
    var fetchAllUsingConfig: @Sendable (_ id: UUID) async throws -> [Alarm]
    var save: @Sendable (_ alarm: Alarm) async throws -> Void
    /// In one save, so either all of them change or none do.
    var saveTogether: @Sendable (_ alarms: [Alarm]) async throws -> Void
    /// Also ends the quiet, so turning an alarm off and on takes back "I'm Up".
    var turnOn: @Sendable (_ id: UUID, _ date: Date) async throws -> Void
    var turnOff: @Sendable (_ id: UUID) async throws -> Void
    /// `nil` ends the quiet.
    var setQuietUntil: @Sendable (_ date: Date?, _ id: UUID) async throws -> Void
    var delete: @Sendable (_ id: UUID) async throws -> Void
    var alarmsStream: @Sendable () async -> AsyncThrowingStream<[Alarm], Error>
}

extension AlarmRepository {
    static func live(local: LocalDataSource = DataSourceContainer.shared.local) -> Self {
        Self(
            fetchAll: {
                try await local.fetchAll(Alarm.self, sortedBy: .upBy, ascending: true)
            },
            fetch: { id in
                try await local.fetchOne(Alarm.self, id: id)
            },
            fetchAllUsingConfig: { id in
                try await local.fetchAll(
                    Alarm.self,
                    matching: Query([.equal(field: .configId, value: id)]),
                    sortedBy: .upBy,
                    ascending: true
                )
            },
            save: { alarm in
                try await local.upsert(alarm)
            },
            saveTogether: { alarms in
                try await local.upsertTogether(alarms)
            },
            turnOn: { id, date in
                try await local.update(Alarm.self, id: id) { alarm in
                    alarm.turnedOnAt = date
                    alarm.quietUntil = nil
                }
            },
            turnOff: { id in
                try await local.update(Alarm.self, id: id) { $0.turnedOnAt = nil }
            },
            setQuietUntil: { date, id in
                try await local.update(Alarm.self, id: id) { $0.quietUntil = date }
            },
            delete: { id in
                try await local.delete(Alarm.self, id: id)
            },
            alarmsStream: {
                local.observeAll(Alarm.self, sortedBy: .upBy, ascending: true)
            }
        )
    }
}
