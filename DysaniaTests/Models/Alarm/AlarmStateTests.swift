@testable import Dysania
import Foundation
import Testing

/// When an alarm is on, quiet, about to ring, locked or over. Unless it says
/// otherwise, it's Wednesday 10 March in Dublin and rings go at 6:50, 6:55 and 7:00.
struct AlarmStateTests {
    private let calendar = Calendar.dublin

    private func on(_ alarm: Alarm, _ date: Date) -> Bool {
        alarm.isOn(at: date, calendar: calendar)
    }

    // MARK: - On and off

    @Test func anAlarmThatIsOffIsNeverOn() {
        let once = Alarm.sample(turnedOnAt: nil)
        let daily = Alarm.sample(weekdays: .everyDay, turnedOnAt: nil)
        for alarm in [once, daily] {
            #expect(!on(alarm, calendar.at(3, 10, 6, 55)))
            #expect(alarm.nextUpBy(after: calendar.at(3, 10, 5), calendar: calendar) == nil)
            #expect(alarm.wakeUp(at: calendar.at(3, 10, 6, 55), calendar: calendar) == nil)
            #expect(alarm.systemRings(at: calendar.at(3, 10, 5), calendar: calendar).isEmpty)
        }
    }

    @Test func aOneTimeAlarmIsOnUntilTheTimeToBeUpBy() {
        let alarm = Alarm.sample(turnedOnAt: calendar.at(3, 9, 22))
        #expect(on(alarm, calendar.at(3, 9, 22)))
        #expect(on(alarm, calendar.at(3, 10, 6, 59, 59)))
        #expect(!on(alarm, calendar.at(3, 10, 7)))
        #expect(!on(alarm, calendar.at(3, 11, 6, 55)))
    }

    @Test func aRepeatingAlarmStaysOn() {
        let alarm = Alarm.sample(weekdays: [.wednesday], turnedOnAt: calendar.at(3, 9, 22))
        #expect(on(alarm, calendar.at(3, 10, 7)))
        #expect(on(alarm, calendar.at(3, 12, 12)))
    }

    // MARK: - The next time to be up by

    @Test func aOneTimeAlarmIsForTheFirstTimeAfterItWasTurnedOn() {
        let beforeSeven = Alarm.sample(turnedOnAt: calendar.at(3, 10, 6, 59))
        #expect(beforeSeven.nextUpBy(after: calendar.at(3, 10, 6, 59), calendar: calendar) == calendar.at(3, 10, 7))
        let atSeven = Alarm.sample(turnedOnAt: calendar.at(3, 10, 7))
        #expect(atSeven.nextUpBy(after: calendar.at(3, 10, 7), calendar: calendar) == calendar.at(3, 11, 7))
    }

    @Test func midnightIsTheStartOfTheNextDay() {
        let alarm = Alarm.sample(upBy: .at(0), turnedOnAt: calendar.at(3, 9, 23, 30))
        #expect(alarm.nextUpBy(after: calendar.at(3, 9, 23, 30), calendar: calendar) == calendar.at(3, 10, 0))
    }

    @Test(arguments: [
        ([Weekday.wednesday], 10, 6, 10),
        ([.wednesday], 10, 7, 17),
        ([.wednesday, .friday], 10, 7, 12),
        ([.monday], 10, 12, 15),
        ([.sunday], 13, 12, 14)
    ])
    func aRepeatingAlarmIsForTheFirstOfItsDays(days: [Weekday], day: Int, hour: Int, next: Int) {
        let alarm = Alarm.sample(weekdays: Set(days), turnedOnAt: calendar.at(3, 1, 12))
        #expect(alarm.nextUpBy(after: calendar.at(3, day, hour), calendar: calendar) == calendar.at(3, next, 7))
    }

    @Test func sevenIsSevenWhereverTheUserIs() {
        let landed = Calendar.tokyo.at(3, 10, 5)
        let alarm = Alarm.sample(weekdays: .everyDay, turnedOnAt: calendar.at(3, 1, 12))
        #expect(alarm.nextUpBy(after: landed, calendar: .tokyo) == Calendar.tokyo.at(3, 10, 7))
        #expect(alarm.nextUpBy(after: landed, calendar: .dublin) == Calendar.dublin.at(3, 10, 7))
    }

    // MARK: - Quiet

    @Test func quietEndsAtItsTime() {
        let alarm = Alarm.sample(
            weekdays: .everyDay, turnedOnAt: calendar.at(3, 1, 12), quietUntil: calendar.at(3, 10, 7)
        )
        #expect(alarm.isQuiet(at: calendar.at(3, 10, 6, 59, 59)))
        #expect(!alarm.isQuiet(at: calendar.at(3, 10, 7)))
        #expect(!Alarm.sample(turnedOnAt: calendar.at(3, 10, 5)).isQuiet(at: calendar.at(3, 10, 6)))
    }

    @Test func nothingIsLeftToWakeUpFromWhileItsQuiet() {
        let alarm = Alarm.sample(
            weekdays: .everyDay, turnedOnAt: calendar.at(3, 1, 12), quietUntil: calendar.at(3, 10, 7)
        )
        #expect(alarm.wakeUp(at: calendar.at(3, 10, 6, 56), calendar: calendar) == nil)
        #expect(!alarm.isActive(at: calendar.at(3, 10, 6, 56), calendar: calendar))
        #expect(on(alarm, calendar.at(3, 10, 6, 56)))
        // The next morning is like any other.
        #expect(alarm.isActive(at: calendar.at(3, 11, 6, 56), calendar: calendar))
    }

    // MARK: - About to ring, and ringing

    @Test func imUpShowsFromAnHourBeforeTheFirstRing() throws {
        let alarm = Alarm.sample(turnedOnAt: calendar.at(3, 9, 22))
        #expect(alarm.wakeUp(at: calendar.at(3, 10, 5, 49, 59), calendar: calendar) == nil)
        let wakeUp = try #require(alarm.wakeUp(at: calendar.at(3, 10, 5, 50), calendar: calendar))
        #expect(wakeUp.alarmId == alarm.id)
        #expect(wakeUp.upBy == alarm.upBy)
        #expect(!wakeUp.hasRung)
        #expect(wakeUp.ringsLeft == [calendar.at(3, 10, 6, 50), calendar.at(3, 10, 6, 55), calendar.at(3, 10, 7)])
    }

    @Test func itLocksWithTheFirstRingAndOpensWithTheLast() {
        for weekdays in [[], .everyDay] as [Set<Weekday>] {
            let alarm = Alarm.sample(weekdays: weekdays, turnedOnAt: calendar.at(3, 9, 22))
            #expect(!alarm.isActive(at: calendar.at(3, 10, 6, 49, 59), calendar: calendar))
            #expect(alarm.isActive(at: calendar.at(3, 10, 6, 50), calendar: calendar))
            #expect(alarm.isActive(at: calendar.at(3, 10, 6, 59, 59), calendar: calendar))
            #expect(!alarm.isActive(at: calendar.at(3, 10, 7), calendar: calendar))
        }
    }

    @Test func theRingsLeftGoDownOneByOne() {
        let alarm = Alarm.sample(turnedOnAt: calendar.at(3, 9, 22))
        #expect(alarm.wakeUp(at: calendar.at(3, 10, 6, 50), calendar: calendar)?.ringsLeft
            == [calendar.at(3, 10, 6, 55), calendar.at(3, 10, 7)])
        #expect(alarm.wakeUp(at: calendar.at(3, 10, 6, 55), calendar: calendar)?.ringsLeft == [calendar.at(3, 10, 7)])
        #expect(alarm.wakeUp(at: calendar.at(3, 10, 7), calendar: calendar) == nil)
    }

    @Test func withoutARingAtTheEndItIsOverAfterTheLastOne() {
        let alarm = Alarm.sample(rings: [30, 20], turnedOnAt: calendar.at(3, 9, 22))
        #expect(alarm.isActive(at: calendar.at(3, 10, 6, 39, 59), calendar: calendar))
        #expect(alarm.wakeUp(at: calendar.at(3, 10, 6, 40), calendar: calendar) == nil)
    }

    @Test func anAlarmWithOneRingIsNeverLocked() {
        let alarm = Alarm.sample(rings: [0], turnedOnAt: calendar.at(3, 9, 22))
        #expect(alarm.wakeUp(at: calendar.at(3, 10, 6), calendar: calendar)?.hasRung == false)
        #expect(!alarm.isActive(at: calendar.at(3, 10, 6, 59, 59), calendar: calendar))
        #expect(alarm.wakeUp(at: calendar.at(3, 10, 7), calendar: calendar) == nil)
    }

    @Test func anAlarmWithoutRingsHasNothingToWakeUpFrom() {
        let alarm = Alarm.sample(rings: [], turnedOnAt: calendar.at(3, 9, 22))
        #expect(alarm.wakeUp(at: calendar.at(3, 10, 6, 55), calendar: calendar) == nil)
    }

    @Test func ringsTheEveningBeforeCountToo() {
        let alarm = Alarm.sample(rings: [540, 0], turnedOnAt: calendar.at(3, 9, 12))
        #expect(alarm.wakeUp(at: calendar.at(3, 9, 20, 59), calendar: calendar) == nil)
        #expect(alarm.wakeUp(at: calendar.at(3, 9, 21), calendar: calendar)?.hasRung == false)
        #expect(alarm.isActive(at: calendar.at(3, 9, 22), calendar: calendar))
        #expect(alarm.wakeUp(at: calendar.at(3, 10, 3), calendar: calendar)?.ringsLeft == [calendar.at(3, 10, 7)])
    }

    // MARK: - Set for ten minutes from now

    @Test func ringsFromBeforeItWasTurnedOnDontCount() throws {
        // Turned on at 6:52, so 6:50 never rang and it can still be undone.
        let alarm = Alarm.sample(turnedOnAt: calendar.at(3, 10, 6, 52))
        let wakeUp = try #require(alarm.wakeUp(at: calendar.at(3, 10, 6, 52), calendar: calendar))
        #expect(!wakeUp.hasRung)
        #expect(wakeUp.ringsLeft == [calendar.at(3, 10, 6, 55), calendar.at(3, 10, 7)])
        #expect(!alarm.isActive(at: calendar.at(3, 10, 6, 54, 59), calendar: calendar))
        #expect(alarm.isActive(at: calendar.at(3, 10, 6, 55), calendar: calendar))
    }

    @Test func imUpWaitsForTheFirstRingThatWillGoOff() {
        // 2:00 had passed when it was turned on at 3:00, so 6:50 is the first.
        let alarm = Alarm.sample(rings: [300, 10, 0], turnedOnAt: calendar.at(3, 10, 3))
        #expect(alarm.wakeUp(at: calendar.at(3, 10, 5, 49), calendar: calendar) == nil)
        #expect(alarm.wakeUp(at: calendar.at(3, 10, 5, 50), calendar: calendar)?.ringsLeft
            == [calendar.at(3, 10, 6, 50), calendar.at(3, 10, 7)])
    }

    @Test func aRingAtTheVeryMomentItWasTurnedOnDoesntCount() {
        let alarm = Alarm.sample(turnedOnAt: calendar.at(3, 10, 6, 50))
        #expect(!alarm.isActive(at: calendar.at(3, 10, 6, 50), calendar: calendar))
    }

    // MARK: - Other places

    @Test func theSameMomentIsAnotherTimeSomewhereElse() {
        let alarm = Alarm.sample(weekdays: .everyDay, turnedOnAt: calendar.at(3, 1, 12))
        let moment = Calendar.tokyo.at(3, 10, 6, 56)
        #expect(alarm.isActive(at: moment, calendar: .tokyo))
        #expect(!alarm.isActive(at: moment, calendar: .dublin))
    }
}
