@testable import Dysania
import Foundation
import Testing

/// Solving the puzzles, which means being awake. It's Wednesday 10 March in Dublin, and
/// alarms are for 7:00 with rings from 6:50 unless a test says otherwise.
struct EndWakeUpsTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 9, 12))

    private func save(_ alarms: Alarm...) async throws {
        for alarm in alarms { try await app.service.saveAlarm(alarm) }
    }

    private func move(to hour: Int, _ minute: Int, _ second: Int = 0) {
        app.clock.move(to: calendar.at(3, 10, hour, minute, second))
        app.ios.ring()
    }

    private func stored(_ alarm: Alarm) async throws -> Alarm {
        try #require(try await app.alarms.fetch(alarm.id))
    }

    // MARK: - Alarms that have started

    @Test func everyAlarmThatHasStartedIsOver() async throws {
        let once = Alarm.sample(turnedOnAt: app.clock.now)
        let repeating = Alarm.sample(upBy: .at(7, 30), weekdays: .everyDay, rings: [45, 30, 0], turnedOnAt: app.clock.now)
        try await save(once, repeating)
        move(to: 6, 52)
        #expect(app.ios.ringing.count == 2)
        let next = try await app.service.endWakeUps()
        #expect(try await stored(once).turnedOnAt == nil)
        #expect(try await stored(repeating).quietUntil == calendar.at(3, 10, 7, 30))
        #expect(app.ios.ringing.isEmpty)
        #expect(next == calendar.at(3, 11, 6, 45))
        // Nothing more today, and all of it tomorrow.
        app.clock.move(to: calendar.at(3, 10, 23))
        #expect(app.ios.ring() == 0)
        app.clock.move(to: calendar.at(3, 11, 8))
        #expect(app.ios.ring() == 3)
    }

    /// At 6:15 the second one hasn't rung yet, but it would before the first is over.
    @Test func oneThatStartsBeforeTheyAreOverIsToo() async throws {
        let first = Alarm.sample(rings: [60, 30, 0], turnedOnAt: app.clock.now)
        let second = Alarm.sample(upBy: .at(8), weekdays: .workdays, rings: [60, 0], turnedOnAt: app.clock.now)
        try await save(first, second)
        move(to: 6, 15)
        _ = try await app.service.endWakeUps()
        #expect(try await stored(first).turnedOnAt == nil)
        #expect(try await stored(second).quietUntil == calendar.at(3, 10, 8))
    }

    @Test func oneForLaterStillRings() async throws {
        let first = Alarm.sample(turnedOnAt: app.clock.now)
        let later = Alarm.sample(upBy: .at(7, 30), turnedOnAt: app.clock.now)
        try await save(first, later)
        move(to: 6, 52)
        #expect(try await app.service.endWakeUps() == calendar.at(3, 10, 7, 20))
        #expect(try await stored(later) == later)
        #expect(app.ios.schedules == [.once(.at(7, 20)), .once(.at(7, 25)), .once(.at(7, 30))])
    }

    /// It overlaps the second one, which hasn't started either.
    @Test func aChainOfAlarmsIsNotOneMorning() async throws {
        let first = Alarm.sample(rings: [30, 0], turnedOnAt: app.clock.now)
        let second = Alarm.sample(upBy: .at(8), rings: [60, 0], turnedOnAt: app.clock.now)
        let third = Alarm.sample(upBy: .at(9), rings: [70, 0], turnedOnAt: app.clock.now)
        try await save(first, second, third)
        move(to: 6, 31)
        #expect(try await app.service.endWakeUps() == calendar.at(3, 10, 7, 50))
        #expect(try await stored(second).turnedOnAt == nil)
        #expect(try await stored(third) == third)
    }

    // MARK: - The last ring

    /// It went off while the puzzles were being solved.
    @Test(arguments: [[], .everyDay] as [Set<Weekday>])
    func theLastRingStopsToo(weekdays: Set<Weekday>) async throws {
        let alarm = Alarm.sample(weekdays: weekdays, turnedOnAt: app.clock.now)
        try await save(alarm)
        move(to: 7, 0, 20)
        #expect(!app.ios.ringing.isEmpty)
        let next = try await app.service.endWakeUps()
        #expect(app.ios.ringing.isEmpty)
        // Its time is over, so tomorrow isn't touched.
        #expect(try await stored(alarm) == alarm)
        #expect(next == (weekdays.isEmpty ? nil : calendar.at(3, 11, 6, 50)))
    }

    @Test func withNothingGoingOnNothingChanges() async throws {
        let alarm = Alarm.sample(weekdays: .everyDay, turnedOnAt: app.clock.now)
        try await save(alarm)
        #expect(try await app.service.endWakeUps() == calendar.at(3, 10, 6, 50))
        #expect(try await stored(alarm) == alarm)
    }

    // MARK: - The next ring

    /// The last ring is ten minutes before the time to be up by, and it's in between.
    @Test func theNextRingIsNeverOneThatHasRung() {
        let alarm = Alarm.sample(weekdays: .everyDay, rings: [20, 10], turnedOnAt: calendar.at(3, 1, 12))
        #expect(alarm.nextRing(after: calendar.at(3, 10, 6, 45), calendar: calendar) == calendar.at(3, 10, 6, 50))
        #expect(alarm.nextRing(after: calendar.at(3, 10, 6, 55), calendar: calendar) == calendar.at(3, 11, 6, 40))
        #expect(Alarm.sample(turnedOnAt: nil).nextRing(after: calendar.at(3, 10, 6), calendar: calendar) == nil)
    }

    @Test func ringsLeftAreTheOnesThatWouldStop() {
        let now = calendar.at(3, 9, 12)
        let first = Alarm.sample(turnedOnAt: now)
        let second = Alarm.sample(upBy: .at(7, 20), rings: [20, 10, 0], turnedOnAt: now)
        let later = Alarm.sample(upBy: .at(9), turnedOnAt: now)
        let alarms = [first, second, later]
        #expect(alarms.ringsLeft(at: calendar.at(3, 10, 6, 49), calendar: calendar) == 0)
        #expect(alarms.ringsLeft(at: calendar.at(3, 10, 6, 50), calendar: calendar) == 5)
        #expect(alarms.ringsLeft(at: calendar.at(3, 10, 6, 55), calendar: calendar) == 4)
        #expect(alarms.ringsLeft(at: calendar.at(3, 10, 7, 20), calendar: calendar) == 0)
    }

    // MARK: - What's left

    @Test func ringsAreLeftFromTheFirstUntilTheLast() async throws {
        try await app.service.saveAlarm(.sample(turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 49))
        #expect(try await !app.service.hasRingsLeft())
        app.clock.move(to: calendar.at(3, 10, 6, 50))
        #expect(try await app.service.hasRingsLeft())
        app.clock.move(to: calendar.at(3, 10, 7))
        #expect(try await !app.service.hasRingsLeft())
    }

    // MARK: - Failures

    @Test func itSaysSoWhenItCouldntBeStored() async throws {
        try await save(.sample(turnedOnAt: app.clock.now))
        move(to: 6, 52)
        var broken = app.alarms
        broken.saveTogether = { _ in throw Broken() }
        await #expect(throws: AlarmServiceError.notSaved) {
            try await app.service(alarms: broken, alarmKit: .unexpected).endWakeUps()
        }
    }

    @Test func itSaysSoWhenIOSMayStillRing() async throws {
        try await save(.sample(turnedOnAt: app.clock.now))
        move(to: 6, 52)
        var ios = app.ios.client
        ios.stop = { _ in throw Broken() }
        await #expect(throws: AlarmServiceError.notScheduled) { try await app.service(alarmKit: ios).endWakeUps() }
        // Trying again finishes it.
        _ = try await app.service.endWakeUps()
        #expect(app.ios.rings.isEmpty)
    }

    /// Keeping a daily alarm quiet for one morning takes extra rings for next week. Without
    /// room for those, today's are still off and tomorrow's are all there.
    @Test func noRoomForNextWeekDoesntChangeTodayOrTomorrow() async throws {
        try await save(.sample(weekdays: .everyDay, turnedOnAt: app.clock.now))
        move(to: 6, 52)
        app.ios.setRoom(for: 3)
        _ = try await app.service.endWakeUps()
        #expect(app.ios.ringing.isEmpty)
        app.clock.move(to: calendar.at(3, 10, 23))
        #expect(app.ios.ring() == 0)
        app.clock.move(to: calendar.at(3, 11, 8))
        #expect(app.ios.ring() == 3)
    }
}
