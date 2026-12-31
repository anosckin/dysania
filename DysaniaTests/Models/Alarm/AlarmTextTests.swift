@testable import Dysania
import Foundation
import Testing

/// It's Wednesday 10 March in Dublin, unless a test says otherwise.
struct AlarmTextTests {
    private let calendar = Calendar.dublin

    // MARK: - Name

    @Test func anAlarmWithoutANameGoesByItsTime() {
        #expect(Alarm.sample(turnedOnAt: nil).label == ClockTime.at(7).text)
        #expect(Alarm.sample(name: "Gym", turnedOnAt: nil).label == "Gym")
    }

    // MARK: - Rings

    @Test func ringsAreCountedFromTheFirst() {
        #expect(Alarm.sample(turnedOnAt: nil).ringsText == "3 rings from \(ClockTime.at(6, 50).text)")
        #expect(Alarm.sample(rings: [0], turnedOnAt: nil).ringsText == "1 ring at \(ClockTime.at(7).text)")
        #expect(Alarm.sample(rings: [20], turnedOnAt: nil).ringsText == "1 ring at \(ClockTime.at(6, 40).text)")
    }

    // MARK: - Days

    @Test func aOneTimeAlarmSaysTodayOrTomorrow() {
        let alarm = Alarm.sample(turnedOnAt: calendar.at(3, 9, 22))
        #expect(alarm.daysText(at: calendar.at(3, 9, 23, 59), calendar: calendar) == "Tomorrow")
        #expect(alarm.daysText(at: calendar.at(3, 10, 0), calendar: calendar) == "Today")
        #expect(alarm.daysText(at: calendar.at(3, 10, 6, 59), calendar: calendar) == "Today")
    }

    @Test func aOneTimeAlarmThatIsOffOrOverSaysOnce() {
        #expect(Alarm.sample(turnedOnAt: nil).daysText(at: calendar.at(3, 10, 6), calendar: calendar) == "Once")
        let over = Alarm.sample(turnedOnAt: calendar.at(3, 9, 22))
        #expect(over.daysText(at: calendar.at(3, 10, 7), calendar: calendar) == "Once")
    }

    @Test func todayIsTheDayWhereTheUserIs() {
        let tokyo = Calendar.tokyo
        let alarm = Alarm.sample(turnedOnAt: tokyo.at(3, 10, 0, 30))
        #expect(alarm.daysText(at: tokyo.at(3, 10, 0, 30), calendar: tokyo) == "Today")
    }

    @Test(arguments: [
        (.everyDay, "Every day"),
        (.workdays, "Weekdays"),
        ([.saturday, .sunday], "Weekends")
    ] as [(Set<Weekday>, String)])
    func commonDaysHaveAName(weekdays: Set<Weekday>, text: String) {
        // Off or on, the days are the same.
        for turnedOnAt in [nil, calendar.at(3, 9, 22)] {
            let alarm = Alarm.sample(weekdays: weekdays, turnedOnAt: turnedOnAt)
            #expect(alarm.daysText(at: calendar.at(3, 10, 12), calendar: calendar) == text)
        }
    }

    @Test func otherDaysAreInTheCalendarsOrder() {
        let alarm = Alarm.sample(weekdays: [.sunday, .friday, .monday], turnedOnAt: nil)
        let now = calendar.at(3, 10, 12)
        #expect(alarm.daysText(at: now, calendar: calendar) == text(.monday, .friday, .sunday))
        var american = calendar
        american.firstWeekday = 1
        #expect(alarm.daysText(at: now, calendar: american) == text(.sunday, .monday, .friday))
        #expect(Alarm.sample(weekdays: [.friday], turnedOnAt: nil).daysText(at: now, calendar: calendar) == text(.friday))
    }

    private func text(_ days: Weekday...) -> String {
        days.map(\.shortName).joined(separator: ", ")
    }

    // MARK: - Quiet

    @Test(arguments: [
        (.everyDay, .thursday), (.workdays, .thursday), ([.wednesday, .saturday], .saturday), ([.wednesday], .wednesday)
    ] as [(Set<Weekday>, Weekday)])
    func quietLastsUntilTheNextDayItRings(weekdays: Set<Weekday>, next: Weekday) {
        let alarm = Alarm.sample(weekdays: weekdays, turnedOnAt: calendar.at(3, 1, 12), quietUntil: calendar.at(3, 10, 7))
        #expect(alarm.daysText(at: calendar.at(3, 10, 6, 30), calendar: calendar) == "Quiet until \(next.name)")
        #expect(!alarm.daysText(at: calendar.at(3, 10, 7), calendar: calendar).contains("Quiet"))
    }

    @Test func theQuietDayIsTheOneWhereTheUserIs() {
        // Thursday morning in Tokyo is still Wednesday in Dublin.
        let tokyo = Calendar.tokyo
        let alarm = Alarm.sample(weekdays: .everyDay, turnedOnAt: tokyo.at(3, 1, 12), quietUntil: tokyo.at(3, 10, 7))
        #expect(alarm.daysText(at: tokyo.at(3, 10, 6, 30), calendar: tokyo) == "Quiet until \(Weekday.thursday.name)")
    }

    @Test func turnedOffDuringTheQuietItSaysItsDays() {
        let alarm = Alarm.sample(weekdays: .everyDay, turnedOnAt: nil, quietUntil: calendar.at(3, 10, 7))
        #expect(alarm.daysText(at: calendar.at(3, 10, 6, 30), calendar: calendar) == "Every day")
    }

    // MARK: - Skipping

    @Test func skippingNamesTheDayAndWhenItRingsAgain() {
        let now = calendar.at(3, 9, 20)
        let alarm = Alarm.sample(name: "Work", weekdays: .workdays, turnedOnAt: calendar.at(3, 1, 12))
        #expect(alarm.skipDay(at: now, calendar: calendar) == "Wednesday")
        #expect(alarm.skippedDay(at: now, calendar: calendar) == nil)
        #expect(alarm.skipExplanation(at: now, calendar: calendar) == "Work won't ring on Wednesday. It rings again on Thursday.")
        let friday = calendar.at(3, 12, 5)
        #expect(alarm.skipExplanation(at: friday, calendar: calendar) == "Work won't ring on Friday. It rings again on Monday.")
    }

    @Test func anAlarmForOneDayAWeekRingsAgainAWeekLater() {
        let alarm = Alarm.sample(weekdays: [.wednesday], turnedOnAt: calendar.at(3, 1, 12))
        #expect(alarm.skipExplanation(at: calendar.at(3, 9, 20), calendar: calendar)
            == "\(ClockTime.at(7).text) won't ring on Wednesday. It rings again the Wednesday after.")
    }

    @Test func aSkippedDayCanBeBroughtBackUntilItsFirstRing() {
        let alarm = Alarm.sample(weekdays: .everyDay, turnedOnAt: calendar.at(3, 1, 12), quietUntil: calendar.at(3, 10, 7))
        #expect(alarm.skipDay(at: calendar.at(3, 9, 20), calendar: calendar) == nil)
        #expect(alarm.skippedDay(at: calendar.at(3, 9, 20), calendar: calendar) == "Wednesday")
        #expect(alarm.skippedDay(at: calendar.at(3, 10, 6, 49), calendar: calendar) == "Wednesday")
        #expect(alarm.skippedDay(at: calendar.at(3, 10, 6, 50), calendar: calendar) == nil)
        // Over, so the next day is the one to skip.
        #expect(alarm.skipDay(at: calendar.at(3, 10, 7), calendar: calendar) == "Thursday")
    }

    @Test func thereIsNothingToSkipOnceOrOffOrWhileItRings() {
        let now = calendar.at(3, 10, 6, 52)
        #expect(Alarm.sample(turnedOnAt: calendar.at(3, 9, 12)).skipDay(at: calendar.at(3, 9, 20), calendar: calendar) == nil)
        #expect(Alarm.sample(weekdays: .everyDay, turnedOnAt: nil).skipDay(at: now, calendar: calendar) == nil)
        #expect(Alarm.sample(weekdays: .everyDay, turnedOnAt: calendar.at(3, 9, 12)).skipDay(at: now, calendar: calendar) == nil)
    }

    // MARK: - The rings left on "I'm Up"

    @Test func theRingsLeftSayWhenTheNextOneIs() {
        let first = calendar.at(3, 10, 6, 55), last = calendar.at(3, 10, 7)
        func text(_ rings: [Date]) -> String {
            WakeUp(alarmId: UUID(), upBy: .at(7), ringsLeft: rings, hasRung: true).ringsLeftText
        }
        #expect(text([first, last]) == "2 rings left, next at \(first.formatted(date: .omitted, time: .shortened))")
        #expect(text([last]) == "1 ring left, at \(last.formatted(date: .omitted, time: .shortened))")
    }
}
