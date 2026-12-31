@testable import Dysania
import Foundation
import Testing

/// Saving, turning on and off, and deleting. It's 5:00 on Wednesday 10 March in
/// Dublin, and the alarm is for 7:00 with rings from 6:50.
struct AlarmChangesTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 10, 5))

    private func saved(_ alarm: Alarm) async throws -> Alarm {
        try await app.service.saveAlarm(alarm)
        _ = app.ios.takeCalls()
        return alarm
    }

    // MARK: - Changes

    @Test func aSavedAlarmIsStoredAndRings() async throws {
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        try await app.service.saveAlarm(alarm)
        #expect(try await app.alarms.fetchAll() == [alarm])
        #expect(app.ios.rings.count == 3)
    }

    @Test func anEditedAlarmRingsAtItsNewTimes() async throws {
        var alarm = try await saved(.sample(turnedOnAt: app.clock.now))
        alarm.upBy = .at(8)
        alarm.rings = [15, 0]
        try await app.service.saveAlarm(alarm)
        #expect(try await app.alarms.fetchAll() == [alarm])
        #expect(app.ios.schedules == [.once(.at(7, 45)), .once(.at(8))])
    }

    @Test func aRenamedAlarmRingsUnderItsNewName() async throws {
        var alarm = try await saved(.sample(turnedOnAt: app.clock.now))
        let old = Set(app.ios.rings.map(\.id))
        alarm.name = "Gym"
        try await app.service.saveAlarm(alarm)
        #expect(try await app.alarms.fetch(alarm.id)?.name == "Gym")
        #expect(Set(app.ios.rings.map(\.id)) == Set([10, 5, 0].map { SystemRing.id(alarmId: alarm.id, name: "Gym", ring: $0) }))
        #expect(Set(app.ios.rings.map(\.id)).isDisjoint(with: old))
        #expect(app.ios.schedules == [.once(.at(6, 50)), .once(.at(6, 55)), .once(.at(7))])
    }

    @Test func turningOnStartsFromNow() async throws {
        let alarm = try await saved(.sample(turnedOnAt: nil))
        app.clock.move(to: calendar.at(3, 10, 6, 52))
        try await app.service.turnOn(alarm.id)
        #expect(try await app.alarms.fetch(alarm.id)?.turnedOnAt == app.clock.now)
        #expect(app.ios.schedules == [.once(.at(6, 55)), .once(.at(7))])
    }

    @Test func turningOffAndOnTakesBackImUp() async throws {
        let alarm = try await saved(.sample(weekdays: .everyDay, turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 30))
        try await app.service.markUp(alarm.id)
        #expect(!app.ios.schedules.contains(.weekly(.at(7), .everyDay)))
        try await app.service.turnOff(alarm.id)
        try await app.service.turnOn(alarm.id)
        #expect(try await app.alarms.fetch(alarm.id)?.quietUntil == nil)
        #expect(app.ios.schedules == [.weekly(.at(6, 50), .everyDay), .weekly(.at(6, 55), .everyDay), .weekly(.at(7), .everyDay)])
    }

    @Test func turningOffAndDeletingCancelOnlyThatAlarm() async throws {
        let other = try await saved(.sample(upBy: .at(9), rings: [0], turnedOnAt: app.clock.now))
        let first = try await saved(.sample(turnedOnAt: app.clock.now))
        try await app.service.turnOff(first.id)
        #expect(app.ios.schedules == [.once(.at(9))])
        #expect(try await app.alarms.fetch(first.id)?.turnedOnAt == nil)

        let second = try await saved(.sample(turnedOnAt: app.clock.now))
        try await app.service.delete(second.id)
        #expect(app.ios.schedules == [.once(.at(9))])
        #expect(try await Set(app.alarms.fetchAll().map(\.id)) == [other.id, first.id])
    }

    @Test func aDeletedAlarmStaysGone() async throws {
        let alarm = try await saved(.sample(turnedOnAt: app.clock.now))
        try await app.service.delete(alarm.id)
        try await app.service.turnOn(alarm.id)
        try await app.service.turnOff(alarm.id)
        try await app.service.delete(alarm.id)
        #expect(try await app.alarms.fetchAll().isEmpty)
        #expect(app.ios.rings.isEmpty)
    }

    // MARK: - Locked while it's ringing

    @Test(arguments: [[], .everyDay] as [Set<Weekday>])
    func nothingEndsAnAlarmPartOfTheWayThroughItsRings(weekdays: Set<Weekday>) async throws {
        let alarm = try await saved(.sample(weekdays: weekdays, turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 50))
        app.ios.ring()
        // Also not by saving an editor that was open since before the first ring.
        var later = alarm
        later.upBy = .at(23)
        await #expect(throws: AlarmServiceError.active) { try await app.service.saveAlarm(later) }
        await #expect(throws: AlarmServiceError.active) { try await app.service.turnOff(alarm.id) }
        await #expect(throws: AlarmServiceError.active) { try await app.service.delete(alarm.id) }
        #expect(try await app.alarms.fetchAll() == [alarm])
        #expect(app.ios.takeCalls().isEmpty)
        #expect(!app.ios.ringing.isEmpty)
    }

    @Test func beforeTheFirstRingAndAfterTheLastItCanBeChanged() async throws {
        for (hour, minute, second) in [(6, 49, 59), (7, 0, 0)] {
            app.clock.move(to: calendar.at(3, 10, 5))
            let alarm = try await saved(.sample(turnedOnAt: app.clock.now))
            app.clock.move(to: calendar.at(3, 10, hour, minute, second))
            try await app.service.turnOff(alarm.id)
            try await app.service.delete(alarm.id)
            #expect(try await app.alarms.fetchAll().isEmpty)
        }
    }

    @Test func anotherAlarmCanBeChangedWhileOneRings() async throws {
        _ = try await saved(.sample(turnedOnAt: app.clock.now))
        let other = try await saved(.sample(upBy: .at(9), turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 50))
        try await app.service.turnOff(other.id)
        try await app.service.saveAlarm(.sample(upBy: .at(10), turnedOnAt: app.clock.now))
        #expect(try await app.alarms.fetchAll().count == 3)
    }

    @Test func theLockIsReadInTheUsersTimeZone() async throws {
        let app = TestApp(at: Calendar.tokyo.at(3, 10, 5), calendar: .tokyo)
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        try await app.service.saveAlarm(alarm)
        app.clock.move(to: Calendar.tokyo.at(3, 10, 6, 52))
        await #expect(throws: AlarmServiceError.active) { try await app.service.turnOff(alarm.id) }
    }

    // MARK: - Failures

    @Test func aChangeThatIsntStoredDoesntReachIOS() async throws {
        let alarm = try await saved(.sample(turnedOnAt: app.clock.now))
        var broken = app.alarms
        broken.save = { _ in throw Broken() }
        broken.turnOn = { _, _ in throw Broken() }
        broken.turnOff = { _ in throw Broken() }
        broken.delete = { _ in throw Broken() }
        let service = app.service(alarms: broken, alarmKit: .unexpected)
        await #expect(throws: AlarmServiceError.notSaved) { try await service.saveAlarm(alarm) }
        await #expect(throws: AlarmServiceError.notSaved) { try await service.turnOn(alarm.id) }
        await #expect(throws: AlarmServiceError.notSaved) { try await service.turnOff(alarm.id) }
        await #expect(throws: AlarmServiceError.notSaved) { try await service.delete(alarm.id) }
        #expect(app.ios.rings.count == 3)
    }

    /// It may be ringing, so it isn't changed.
    @Test func withoutKnowingIfItsRingingNothingChanges() async throws {
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        var broken = AlarmRepository.unexpected
        broken.fetch = { _ in throw Broken() }
        let service = app.service(alarms: broken, alarmKit: .unexpected)
        await #expect(throws: AlarmServiceError.notSaved) { try await service.saveAlarm(alarm) }
        await #expect(throws: AlarmServiceError.notSaved) { try await service.turnOff(alarm.id) }
        await #expect(throws: AlarmServiceError.notSaved) { try await service.delete(alarm.id) }
    }

    @Test func aChangeIsKeptWhenIOSDoesntTakeIt() async throws {
        var ios = app.ios.client
        ios.schedule = { _ in throw Broken() }
        let service = app.service(alarmKit: ios)
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        await #expect(throws: AlarmServiceError.notScheduled) { try await service.saveAlarm(alarm) }
        #expect(try await app.alarms.fetchAll() == [alarm])

        app.ios.setRoom(for: 2)
        await #expect(throws: AlarmServiceError.tooManyRings) { try await app.service.turnOn(alarm.id) }
        #expect(try await app.alarms.fetch(alarm.id)?.turnedOnAt != nil)
    }
}
