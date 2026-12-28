@testable import Dysania
import Foundation
import Testing

/// "I'm Up", which stops the rest of a morning's rings and nothing else. It's 6:52 on
/// Wednesday 10 March in Dublin. The alarm is for 7:00 and rang at 6:50.
struct MarkUpTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 10, 6, 52))

    /// Saved the day before, with 6:50 still ringing.
    private func ringing(_ weekdays: Set<Weekday>, _ app: TestApp? = nil) async throws -> Alarm {
        let app = app ?? self.app
        let now = app.clock.now
        app.clock.move(to: calendar.at(3, 9, 12))
        let alarm = Alarm.sample(weekdays: weekdays, turnedOnAt: app.clock.now)
        try await app.service.saveAlarm(alarm)
        app.clock.move(to: calendar.at(3, 10, 6, 50))
        app.ios.ring()
        app.clock.move(to: now)
        return alarm
    }

    @Test func aOneTimeAlarmIsTurnedOff() async throws {
        let alarm = try await ringing([])
        try await app.service.markUp(alarm.id)
        #expect(try await app.alarms.fetch(alarm.id)?.turnedOnAt == nil)
        #expect(app.ios.rings.isEmpty)
    }

    @Test func aRepeatingAlarmIsQuietUntilTheTimeToBeUpBy() async throws {
        let alarm = try await ringing(.everyDay)
        try await app.service.markUp(alarm.id)
        let stored = try #require(try await app.alarms.fetch(alarm.id))
        #expect(stored.quietUntil == calendar.at(3, 10, 7))
        #expect(stored.turnedOnAt == alarm.turnedOnAt)
        #expect(app.ios.ringing.isEmpty)
        // Nothing more today, and all of it tomorrow.
        app.clock.move(to: calendar.at(3, 10, 23))
        #expect(app.ios.ring() == 0)
        app.clock.move(to: calendar.at(3, 11, 7))
        #expect(app.ios.ring() == 3)
    }

    @Test func itWorksFromAnHourBeforeTheFirstRing() async throws {
        let alarm = Alarm.sample(weekdays: .everyDay, turnedOnAt: calendar.at(3, 9, 12))
        try await app.alarms.save(alarm)
        app.clock.move(to: calendar.at(3, 10, 5, 49, 59))
        try await app.service.markUp(alarm.id)
        #expect(try await app.alarms.fetch(alarm.id) == alarm)
        app.clock.move(to: calendar.at(3, 10, 5, 50))
        try await app.service.markUp(alarm.id)
        #expect(try await app.alarms.fetch(alarm.id)?.quietUntil == calendar.at(3, 10, 7))
    }

    /// Finishing the problems a minute late shouldn't silence tomorrow.
    @Test(arguments: [[], .everyDay] as [Set<Weekday>])
    func afterTheTimeToBeUpByItChangesNothing(weekdays: Set<Weekday>) async throws {
        let alarm = try await ringing(weekdays)
        app.clock.move(to: calendar.at(3, 10, 7))
        try await app.service.markUp(alarm.id)
        #expect(try await app.alarms.fetch(alarm.id) == alarm)
        app.clock.move(to: calendar.at(3, 11, 7))
        #expect(weekdays.isEmpty || app.ios.ring() == 3)
    }

    @Test func pressedTwiceItsTheSame() async throws {
        let alarm = try await ringing(.everyDay)
        try await app.service.markUp(alarm.id)
        let once = try await app.alarms.fetch(alarm.id)
        _ = app.ios.takeCalls()
        try await app.service.markUp(alarm.id)
        #expect(try await app.alarms.fetch(alarm.id) == once)
        #expect(app.ios.takeCalls().isEmpty)
    }

    @Test func anotherAlarmStillRings() async throws {
        let alarm = try await ringing([])
        let other = Alarm.sample(upBy: .at(7, 30), turnedOnAt: app.clock.now)
        try await app.service.saveAlarm(other)
        try await app.service.markUp(alarm.id)
        #expect(try await app.alarms.fetch(other.id) == other)
        #expect(app.ios.schedules == [.once(.at(7, 20)), .once(.at(7, 25)), .once(.at(7, 30))])
    }

    @Test func anAlarmThatIsGoneIsFine() async throws {
        try await app.service.markUp(UUID())
        #expect(try await app.alarms.fetchAll().isEmpty)
    }

    /// The first morning in a new place, before anything was synced there.
    @Test func quietIsUntilTheTimeWhereTheUserIs() async throws {
        let tokyo = Calendar.tokyo
        let app = TestApp(at: tokyo.at(3, 10, 6, 52), calendar: .tokyo)
        let alarm = Alarm.sample(weekdays: .everyDay, turnedOnAt: calendar.at(3, 1, 12))
        try await app.alarms.save(alarm)
        try await app.service.markUp(alarm.id)
        #expect(try await app.alarms.fetch(alarm.id)?.quietUntil == tokyo.at(3, 10, 7))
        #expect(app.ios.schedules.contains(.on(tokyo.at(3, 17, 7))))
    }

    // MARK: - Failures

    @Test func itSaysSoWhenItCouldntBeStored() async throws {
        let once = try await ringing([])
        var broken = app.alarms
        broken.turnOff = { _ in throw Broken() }
        await #expect(throws: AlarmServiceError.notSaved) {
            try await app.service(alarms: broken, alarmKit: .unexpected).markUp(once.id)
        }
        try await app.alarms.delete(once.id)

        let repeating = try await ringing(.everyDay)
        broken = app.alarms
        broken.setQuietUntil = { _, _ in throw Broken() }
        await #expect(throws: AlarmServiceError.notSaved) {
            try await app.service(alarms: broken, alarmKit: .unexpected).markUp(repeating.id)
        }
        broken.fetch = { _ in throw Broken() }
        await #expect(throws: AlarmServiceError.notSaved) {
            try await app.service(alarms: broken, alarmKit: .unexpected).markUp(repeating.id)
        }
    }

    @Test func itSaysSoWhenIOSMayStillRing() async throws {
        let alarm = try await ringing([])
        var ios = app.ios.client
        ios.cancel = { _ in throw Broken() }
        await #expect(throws: AlarmServiceError.notScheduled) { try await app.service(alarmKit: ios).markUp(alarm.id) }
        // Trying again finishes it.
        try await app.service.sync()
        #expect(app.ios.rings.isEmpty)
    }
}
