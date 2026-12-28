@testable import Dysania
import Foundation
import Testing

/// Whole weeks, minute by minute. Each ring that goes off is stopped a bit later, which
/// is the only thing that happens unless the test does more. The app is never opened.
struct WholeMorningsTests {
    private let calendar = Calendar.dublin

    /// The rings that went off, in the order they did.
    private func live(
        _ app: TestApp,
        until end: Date,
        everyMinute action: (Date) async throws -> Void = { _ in }
    ) async throws -> [Date] {
        var rang: [Date] = []
        while app.clock.now < end {
            app.clock.move(to: app.clock.now + 60)
            let now = app.clock.now
            let count = app.ios.ring()
            rang += Array(repeating: now, count: count)
            if count > 0 { try await app.service.stopRinging() }
            try await action(now)
        }
        return rang
    }

    private func morning(_ month: Int, _ day: Int) -> [Date] {
        [calendar.at(month, day, 6, 50), calendar.at(month, day, 6, 55), calendar.at(month, day, 7)]
    }

    @Test func aOneTimeAlarmRingsOneMorning() async throws {
        let app = TestApp(at: calendar.at(3, 9, 22))
        try await app.service.saveAlarm(.sample(turnedOnAt: app.clock.now))
        let rang = try await live(app, until: calendar.at(3, 12, 12))
        #expect(rang == morning(3, 10))
        #expect(app.ios.rings.isEmpty)
    }

    @Test func aRepeatingAlarmRingsOnEachOfItsDays() async throws {
        let app = TestApp(at: calendar.at(3, 9, 22))
        try await app.service.saveAlarm(.sample(weekdays: [.wednesday, .sunday], turnedOnAt: app.clock.now))
        let rang = try await live(app, until: calendar.at(3, 22, 0))
        #expect(rang == [10, 14, 17, 21].flatMap { morning(3, $0) })
    }

    /// The one that matters most: being up one Wednesday must not lose the next.
    @Test(arguments: [[.wednesday], [.wednesday, .thursday], .everyDay] as [Set<Weekday>], [(6, 0), (6, 52)])
    func imUpSkipsOneMorningAndNoOther(weekdays: Set<Weekday>, up: (hour: Int, minute: Int)) async throws {
        let app = TestApp(at: calendar.at(3, 9, 22))
        let alarm = Alarm.sample(weekdays: weekdays, turnedOnAt: app.clock.now)
        try await app.service.saveAlarm(alarm)
        let pressed = calendar.at(3, 10, up.hour, up.minute)
        let rang = try await live(app, until: calendar.at(3, 31, 12)) { now in
            if now == pressed { try await app.service.markUp(alarm.id) }
        }

        let days = (10 ... 31).filter { weekdays.contains(Weekday(rawValue: calendar.component(.weekday, from: calendar.at(3, $0, 12)))!) }
        #expect(rang == days.flatMap { morning(3, $0) }.filter { $0 <= pressed || $0 > calendar.at(3, 10, 7) })
    }

    @Test func imUpEveryWeekStillRingsEveryWeek() async throws {
        let app = TestApp(at: calendar.at(3, 9, 22))
        let alarm = Alarm.sample(weekdays: [.wednesday], turnedOnAt: app.clock.now)
        try await app.service.saveAlarm(alarm)
        let presses = [10, 17, 24].map { calendar.at(3, $0, 6, 51) }
        let rang = try await live(app, until: calendar.at(3, 31, 12)) { now in
            if presses.contains(now) { try await app.service.markUp(alarm.id) }
        }
        #expect(rang == [10, 17, 24].map { calendar.at(3, $0, 6, 50) } + morning(3, 31))
    }

    @Test(arguments: [(3, 26, 27, 28), (10, 29, 30, 31)])
    func aClockChangeDoesntMoveTheMorning(month: Int, start: Int, saturday: Int, sunday: Int) async throws {
        let app = TestApp(at: calendar.at(month, start, 22))
        try await app.service.saveAlarm(.sample(weekdays: .everyDay, turnedOnAt: app.clock.now))
        let rang = try await live(app, until: calendar.at(month, sunday, 12))
        #expect(rang == morning(month, saturday) + morning(month, sunday))
    }

    /// The night the clocks go forward, with a ring at 23:00 and the app opened before it.
    @Test func openingTheAppDoesntLoseARing() async throws {
        let app = TestApp(at: calendar.at(3, 27, 20))
        try await app.service.saveAlarm(.sample(rings: [480, 0], turnedOnAt: app.clock.now))
        let rang = try await live(app, until: calendar.at(3, 29, 23)) { now in
            if now == calendar.at(3, 27, 22, 45) { try await app.service.sync() }
        }
        #expect(rang == [calendar.at(3, 27, 23), calendar.at(3, 28, 7)])
    }
}
