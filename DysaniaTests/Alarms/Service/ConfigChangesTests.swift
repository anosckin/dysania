@testable import Dysania
import Foundation
import Testing

/// Changing a config changes the alarms that use it. It's 5:00 on 10 March in Dublin.
struct ConfigChangesTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 10, 5))
    private let config = RingConfig(id: UUID(), name: "No Excuses", rings: [10, 5, 0])

    /// The config, an alarm for 7:00 that uses it and one for 9:00 that doesn't.
    private func save(turnedOnAt: Date? = Calendar.dublin.at(3, 10, 5)) async throws -> (using: Alarm, other: Alarm) {
        let using = Alarm.sample(plan: .config(id: config.id), turnedOnAt: turnedOnAt)
        let other = Alarm.sample(upBy: .at(9), rings: [0], turnedOnAt: app.clock.now)
        try await app.service.saveConfig(config)
        try await app.service.saveAlarm(using)
        try await app.service.saveAlarm(other)
        _ = app.ios.takeCalls()
        return (using, other)
    }

    private var harder: RingConfig {
        RingConfig(id: config.id, name: "Really No Excuses", rings: [30, 0])
    }

    // MARK: - Saving

    @Test func aNewConfigIsStored() async throws {
        try await app.service.saveConfig(config)
        #expect(try await app.configs.fetchAll() == [config])
    }

    @Test func alarmsThatUseItGetItsNewRings() async throws {
        let (using, other) = try await save()
        try await app.service.saveConfig(harder)
        #expect(try await app.configs.fetchAll() == [harder])
        var changed = using
        changed.rings = [30, 0]
        #expect(try await app.alarms.fetchAll() == [changed, other])
        #expect(app.ios.schedules == [.once(.at(6, 30)), .once(.at(7)), .once(.at(9))])
    }

    @Test func anAlarmThatIsOffStaysOff() async throws {
        let (using, _) = try await save(turnedOnAt: nil)
        try await app.service.saveConfig(harder)
        let stored = try await app.alarms.fetch(using.id)
        #expect(stored?.rings == [30, 0])
        #expect(stored?.turnedOnAt == nil)
        #expect(app.ios.schedules == [.once(.at(9))])
    }

    // MARK: - Deleting

    @Test func alarmsKeepTheirRingsWhenItsDeleted() async throws {
        let (using, other) = try await save()
        try await app.service.deleteConfig(config.id)
        #expect(try await app.configs.fetchAll().isEmpty)
        var custom = using
        custom.plan = .custom
        #expect(try await app.alarms.fetchAll() == [custom, other])
        // iOS has them already.
        #expect(app.ios.takeCalls().isEmpty)
        #expect(app.ios.rings.count == 4)
    }

    // MARK: - Locked

    @Test func itsLockedWhileAnAlarmThatUsesItRings() async throws {
        let (using, other) = try await save()
        app.clock.move(to: calendar.at(3, 10, 6, 50))
        await #expect(throws: AlarmServiceError.active) { try await app.service.saveConfig(harder) }
        await #expect(throws: AlarmServiceError.active) { try await app.service.deleteConfig(config.id) }
        #expect(try await app.configs.fetchAll() == [config])
        #expect(try await app.alarms.fetchAll() == [using, other])
        #expect(app.ios.takeCalls().isEmpty)
        // Another config can still be changed.
        try await app.service.saveConfig(RingConfig(id: UUID(), name: "Soft Start", rings: [0]))
    }

    @Test func oneRingingAlarmIsEnoughToLockIt() async throws {
        _ = try await save()
        try await app.service.saveAlarm(.sample(upBy: .at(11), plan: .config(id: config.id), turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 52))
        await #expect(throws: AlarmServiceError.active) { try await app.service.saveConfig(harder) }
        app.clock.move(to: calendar.at(3, 10, 7))
        try await app.service.saveConfig(harder)
    }

    // MARK: - Failures

    @Test func aFailedSaveOrDeleteChangesNothing() async throws {
        let (using, other) = try await save()
        var broken = app.configs
        broken.saveUpdatingAlarms = { _, _ in throw Broken() }
        broken.deleteUpdatingAlarms = { _, _ in throw Broken() }
        let service = app.service(configs: broken, alarmKit: .unexpected)
        await #expect(throws: AlarmServiceError.notSaved) { try await service.saveConfig(harder) }
        await #expect(throws: AlarmServiceError.notSaved) { try await service.deleteConfig(config.id) }
        #expect(try await app.alarms.fetchAll() == [using, other])
    }

    @Test func withoutKnowingWhichAlarmsUseItNothingChanges() async throws {
        var broken = AlarmRepository.unexpected
        broken.fetchAllUsingConfig = { _ in throw Broken() }
        let service = app.service(alarms: broken, alarmKit: .unexpected)
        await #expect(throws: AlarmServiceError.notSaved) { try await service.saveConfig(config) }
        await #expect(throws: AlarmServiceError.notSaved) { try await service.deleteConfig(config.id) }
        #expect(try await app.configs.fetchAll().isEmpty)
    }

    @Test func aConfigIsKeptWhenIOSHasNoRoom() async throws {
        _ = try await save()
        app.ios.setRoom(for: 4)
        let more = RingConfig(id: config.id, name: "No Excuses", rings: [30, 20, 10, 5, 0])
        await #expect(throws: AlarmServiceError.tooManyRings) { try await app.service.saveConfig(more) }
        #expect(try await app.configs.fetchAll() == [more])
    }
}
