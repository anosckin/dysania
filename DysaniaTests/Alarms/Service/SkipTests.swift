@testable import Dysania
import Foundation
import Testing

/// Skipping a repeating alarm once. It's 20:00 on Tuesday 9 March in Dublin, and the
/// alarm is for 7:00 every day with rings from 6:50.
struct SkipTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 9, 20))

    private func saved(_ alarm: Alarm) async throws -> Alarm {
        try await app.service.saveAlarm(alarm)
        return alarm
    }

    private func everyDay() async throws -> Alarm {
        try await saved(.sample(weekdays: .everyDay, turnedOnAt: app.clock.now))
    }

    // MARK: - Skipping

    @Test func theNextRingsStayQuietAndTheOnesAfterRing() async throws {
        let alarm = try await everyDay()
        try await app.service.skipNext(alarm.id)
        let stored = try #require(try await app.alarms.fetch(alarm.id))
        #expect(stored.quietUntil == calendar.at(3, 10, 7))
        #expect(stored.turnedOnAt == alarm.turnedOnAt)
        app.clock.move(to: calendar.at(3, 10, 23))
        #expect(app.ios.ring() == 0)
        app.clock.move(to: calendar.at(3, 11, 7))
        #expect(app.ios.ring() == 3)
    }

    @Test func itWorksUntilTheFirstRing() async throws {
        let alarm = try await everyDay()
        app.clock.move(to: calendar.at(3, 10, 6, 49, 59))
        try await app.service.skipNext(alarm.id)
        #expect(try await app.alarms.fetch(alarm.id)?.quietUntil == calendar.at(3, 10, 7))
    }

    @Test func onceItHasStartedRingingItCantBeSkipped() async throws {
        let alarm = try await everyDay()
        app.clock.move(to: calendar.at(3, 10, 6, 50))
        app.ios.ring()
        await #expect(throws: AlarmServiceError.active) { try await app.service.skipNext(alarm.id) }
        #expect(try await app.alarms.fetch(alarm.id) == alarm)
        #expect(app.ios.ringing.count == 1)
    }

    @Test func afterTheLastRingItsTheNextDaysThatAreSkipped() async throws {
        let alarm = try await saved(.sample(weekdays: .everyDay, rings: [30, 10], turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 55))
        try await app.service.skipNext(alarm.id)
        #expect(try await app.alarms.fetch(alarm.id)?.quietUntil == calendar.at(3, 11, 7))
    }

    @Test func anAlarmThatRingsOnceOrIsOffHasNothingToSkip() async throws {
        let once = try await saved(.sample(turnedOnAt: app.clock.now))
        let off = try await saved(.sample(upBy: .at(8), weekdays: .everyDay, turnedOnAt: nil))
        try await app.service.skipNext(once.id)
        try await app.service.skipNext(off.id)
        try await app.service.skipNext(UUID())
        #expect(try await app.alarms.fetchAll() == [once, off])
    }

    @Test func skippedTwiceItsStillOnlyOneDay() async throws {
        let alarm = try await everyDay()
        try await app.service.skipNext(alarm.id)
        try await app.service.skipNext(alarm.id)
        #expect(try await app.alarms.fetch(alarm.id)?.quietUntil == calendar.at(3, 10, 7))
    }

    @Test func anotherAlarmStillRings() async throws {
        let alarm = try await everyDay()
        _ = try await saved(.sample(upBy: .at(6), weekdays: .everyDay, rings: [0], turnedOnAt: app.clock.now))
        try await app.service.skipNext(alarm.id)
        app.clock.move(to: calendar.at(3, 10, 7))
        #expect(app.ios.ring() == 1)
    }

    // MARK: - Taking it back

    @Test func broughtBackItRingsAfterAll() async throws {
        let alarm = try await everyDay()
        try await app.service.skipNext(alarm.id)
        try await app.service.unskip(alarm.id)
        #expect(try await app.alarms.fetch(alarm.id) == alarm)
        #expect(app.ios.schedules == [.weekly(.at(6, 50), .everyDay), .weekly(.at(6, 55), .everyDay), .weekly(.at(7), .everyDay)])
        app.clock.move(to: calendar.at(3, 10, 7))
        #expect(app.ios.ring() == 3)
    }

    @Test func onceTheFirstRingWouldHaveGoneOffItStaysSkipped() async throws {
        let alarm = try await everyDay()
        try await app.service.skipNext(alarm.id)
        app.clock.move(to: calendar.at(3, 10, 6, 50))
        await #expect(throws: AlarmServiceError.active) { try await app.service.unskip(alarm.id) }
        #expect(try await app.alarms.fetch(alarm.id)?.quietUntil == calendar.at(3, 10, 7))
    }

    @Test func anAlarmThatIsntSkippedStaysAsItIs() async throws {
        let alarm = try await everyDay()
        try await app.service.unskip(alarm.id)
        try await app.service.unskip(UUID())
        #expect(try await app.alarms.fetch(alarm.id) == alarm)
    }

    // MARK: - What can go wrong

    @Test func aSkipThatIsntStoredDoesntReachIOS() async throws {
        let alarm = try await everyDay()
        var broken = app.alarms
        broken.setQuietUntil = { _, _ in throw Broken() }
        let service = app.service(alarms: broken, alarmKit: .unexpected)
        await #expect(throws: AlarmServiceError.notSaved) { try await service.skipNext(alarm.id) }
        try await app.service.skipNext(alarm.id)
        await #expect(throws: AlarmServiceError.notSaved) { try await service.unskip(alarm.id) }
    }
}
