@testable import Dysania
import Foundation
import Testing

/// Nights the clocks change in Dublin. iOS is only told a time on the clock. When
/// that time is skipped it rings as many minutes past the next hour, and when it
/// comes twice it rings the first time. The app has to expect the same.
struct ClockChangeTests {
    private let calendar = Calendar.dublin

    private func due(_ alarm: Alarm, at now: Date) -> [SystemRing.Schedule] {
        alarm.systemRings(at: now, calendar: calendar).filter(\.isDue).map(\.schedule)
    }

    // MARK: - Forward: 1:00 is 2:00

    @Test func aSkippedTimeToBeUpByIsAnHourLater() {
        for weekdays in [[], [.sunday]] as [Set<Weekday>] {
            let alarm = Alarm.sample(upBy: .at(1, 30), weekdays: weekdays, turnedOnAt: calendar.at(3, 27, 22))
            #expect(alarm.nextUpBy(after: calendar.at(3, 27, 22), calendar: calendar) == calendar.at(3, 28, 2, 30))
            #expect(alarm.isOn(at: calendar.at(3, 28, 2, 29), calendar: calendar))
        }
    }

    @Test func skippedRingsAreAnHourLaterToo() {
        for weekdays in [[], [.sunday]] as [Set<Weekday>] {
            let alarm = Alarm.sample(upBy: .at(1, 30), weekdays: weekdays, turnedOnAt: calendar.at(3, 27, 22))
            #expect(alarm.wakeUp(at: calendar.at(3, 28, 2, 19), calendar: calendar)?.ringsLeft == [
                calendar.at(3, 28, 2, 20), calendar.at(3, 28, 2, 25), calendar.at(3, 28, 2, 30)
            ])
            #expect(!alarm.isActive(at: calendar.at(3, 28, 2, 19), calendar: calendar))
            #expect(alarm.isActive(at: calendar.at(3, 28, 2, 20), calendar: calendar))
        }
    }

    @Test func aRingTheEveningBeforeTheClocksGoForwardStillRings() {
        let alarm = Alarm.sample(rings: [480, 0], turnedOnAt: calendar.at(3, 27, 20))
        let evening = calendar.at(3, 27, 22, 45)
        #expect(alarm.systemRings(at: evening, calendar: calendar).map(\.schedule) == [.once(.at(23)), .once(.at(7))])
        #expect(due(alarm, at: evening).isEmpty)
        #expect(!alarm.isActive(at: evening, calendar: calendar))
        #expect(due(alarm, at: calendar.at(3, 27, 23)) == [.once(.at(23))])
        #expect(alarm.isActive(at: calendar.at(3, 27, 23), calendar: calendar))
    }

    @Test func ringsOnBothSidesOfTheGapComeInOrder() {
        // 1:45 is skipped and 2:45 is too late, so that one doesn't ring.
        let alarm = Alarm.sample(upBy: .at(2, 30), rings: [120, 60, 45, 30, 0], turnedOnAt: calendar.at(3, 27, 22))
        #expect(alarm.wakeUp(at: calendar.at(3, 28, 0), calendar: calendar)?.ringsLeft == [
            calendar.at(3, 28, 0, 30), calendar.at(3, 28, 2), calendar.at(3, 28, 2, 30), calendar.at(3, 28, 2, 30)
        ])
    }

    // MARK: - Back: 1:00 to 2:00 comes twice

    @Test func aTimeThatComesTwiceIsTheFirstOne() {
        for weekdays in [[], [.sunday]] as [Set<Weekday>] {
            let alarm = Alarm.sample(upBy: .at(1, 30), weekdays: weekdays, turnedOnAt: calendar.at(10, 30, 22))
            let first = calendar.at(10, 31, 1, 30)
            #expect(alarm.nextUpBy(after: calendar.at(10, 30, 22), calendar: calendar) == first)
            #expect(alarm.isActive(at: calendar.at(10, 31, 1, 20), calendar: calendar))
            #expect(!alarm.isActive(at: first, calendar: calendar))
        }
    }

    @Test func aRingTheEveningBeforeTheClocksGoBackIsntRungTwice() {
        let alarm = Alarm.sample(rings: [480, 0], turnedOnAt: calendar.at(10, 30, 20))
        // It rang at 23:00. Asking for it again would ring on Sunday evening.
        #expect(due(alarm, at: calendar.at(10, 30, 23)) == [.once(.at(23))])
        #expect(alarm.wakeUp(at: calendar.at(10, 30, 23), calendar: calendar)?.ringsLeft == [calendar.at(10, 31, 7)])
    }

    @Test func setInTheMiddleOfTheHourThatComesTwiceItStillRings() {
        // Turned on at 1:40 the first time around, for 1:30 the second time.
        let start = calendar.at(10, 31, 1, 40)
        let alarm = Alarm.sample(upBy: .at(1, 30), turnedOnAt: start)
        #expect(alarm.nextUpBy(after: start, calendar: calendar) == calendar.secondTime(10, 31, 1, 30))
        let rings = alarm.systemRings(at: start, calendar: calendar)
        #expect(rings.map(\.schedule) == [.once(.at(1, 20)), .once(.at(1, 25)), .once(.at(1, 30))])
        #expect(rings.allSatisfy { !$0.isDue })
    }

    // MARK: - The app and iOS

    /// Turned on at noon the day before, for every quarter of an hour until noon.
    @Test(arguments: [(3, 9), (3, 27), (10, 30)], [[], .everyDay] as [Set<Weekday>])
    func theAppExpectsEveryRingWhenIOSRingsIt(day: (month: Int, day: Int), weekdays: Set<Weekday>) throws {
        let noon = calendar.at(day.month, day.day, 12)
        for minutes in stride(from: 0, to: 12 * 60, by: 15) {
            let alarm = Alarm.sample(
                upBy: ClockTime(minutesAfterMidnight: minutes), weekdays: weekdays,
                rings: [480, 60, 45, 30, 20, 15, 10, 5, 0], turnedOnAt: noon
            )
            let end = try #require(alarm.nextUpBy(after: noon, calendar: calendar))
            let rings = alarm.systemRings(at: noon, calendar: calendar)
                .compactMap { $0.schedule.firstRing(askedAt: noon, calendar: calendar) }
                .filter { $0 <= end }
                .sorted()
            let first = try #require(rings.first)
            #expect(rings.last == end)
            #expect(alarm.wakeUp(at: first - 1, calendar: calendar)?.ringsLeft == rings, "Up by \(alarm.upBy)")
        }
    }

    // MARK: - Coming back after "I'm Up"

    @Test func aSkippedRingComesBackAtItsOwnTime() {
        let alarm = Alarm.sample(
            upBy: .at(1, 30), weekdays: [.sunday], turnedOnAt: calendar.at(3, 1, 12), quietUntil: calendar.at(3, 28, 2, 30)
        )
        #expect(alarm.systemRings(at: calendar.at(3, 28, 0, 45), calendar: calendar).map(\.schedule) == [
            .on(calendar.at(4, 4, 1, 20)), .on(calendar.at(4, 4, 1, 25)), .on(calendar.at(4, 4, 1, 30))
        ])
    }

    @Test(arguments: [(3, 21, 3, 28), (10, 24, 10, 31)])
    func aRingComesBackAtTheSameTimeAcrossAClockChange(month: Int, day: Int, nextMonth: Int, nextDay: Int) {
        let alarm = Alarm.sample(
            weekdays: [.sunday], turnedOnAt: calendar.at(3, 1, 12), quietUntil: calendar.at(month, day, 7)
        )
        #expect(alarm.systemRings(at: calendar.at(month, day, 6), calendar: calendar).map(\.schedule) == [
            .on(calendar.at(nextMonth, nextDay, 6, 50)),
            .on(calendar.at(nextMonth, nextDay, 6, 55)),
            .on(calendar.at(nextMonth, nextDay, 7))
        ])
    }
}
