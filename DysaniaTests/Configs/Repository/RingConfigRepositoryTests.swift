@testable import Dysania
import Foundation
import Testing

@Suite(.timeLimit(.minutes(1)))
struct RingConfigRepositoryTests {
    private let configs: RingConfigRepository
    private let alarms: AlarmRepository
    private let config = RingConfig(id: UUID(), name: "No Excuses", rings: [720, 30, 0])

    init() {
        let local = LocalDataSource(stack: CoreDataStack(inMemory: true))
        configs = .live(local: local)
        alarms = .live(local: local)
    }

    @Test func aConfigComesBackAsItWasSaved() async throws {
        try await configs.saveUpdatingAlarms(config, [])
        #expect(try await configs.fetch(config.id) == config)
        #expect(try await configs.fetch(UUID()) == nil)
    }

    @Test func configsAreInOrderOfTheirName() async throws {
        let soft = RingConfig(id: UUID(), name: "Soft Start", rings: [0])
        try await configs.saveUpdatingAlarms(soft, [])
        try await configs.saveUpdatingAlarms(config, [])
        #expect(try await configs.fetchAll() == [config, soft])
    }

    @Test func aConfigIsSavedWithTheAlarmsThatUseIt() async throws {
        let using = Alarm.sample(plan: .config(id: config.id), rings: config.rings, turnedOnAt: nil)
        try await configs.saveUpdatingAlarms(config, [using])
        #expect(try await configs.fetchAll() == [config])
        #expect(try await alarms.fetchAll() == [using])
    }

    @Test func aConfigIsDeletedWithTheAlarmsThatUsedIt() async throws {
        let using = Alarm.sample(plan: .config(id: config.id), turnedOnAt: nil)
        try await configs.saveUpdatingAlarms(config, [using])
        var custom = using
        custom.plan = .custom
        try await configs.deleteUpdatingAlarms(config.id, [custom])
        #expect(try await configs.fetchAll().isEmpty)
        #expect(try await alarms.fetchAll() == [custom])
    }

    @Test func theStreamFollowsTheConfigs() async throws {
        var stream = await configs.configsStream().makeAsyncIterator()
        #expect(try await stream.next() == [])
        try await configs.saveUpdatingAlarms(config, [])
        #expect(try await stream.next() == [config])
        try await configs.deleteUpdatingAlarms(config.id, [])
        #expect(try await stream.next() == [])
    }
}
