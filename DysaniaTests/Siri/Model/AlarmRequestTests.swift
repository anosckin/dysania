@testable import Dysania
import Foundation
import Testing

/// What Siri hands over, as an alarm. It's 5:00 on Wednesday 10 March in Dublin.
struct AlarmRequestTests {
    private let calendar = Calendar.dublin
    private let now = Calendar.dublin.at(3, 10, 5)

    private func request(
        _ time: DateComponents, label: String? = nil, repeating rule: Calendar.RecurrenceRule? = nil
    ) throws(AlarmRequestError) -> AlarmRequest {
        try AlarmRequest(time: time, label: label, recurrence: rule, now: now, calendar: calendar)
    }

    @Test func aTimeMakesAnAlarmThatRingsOnce() throws {
        let request = try request(DateComponents(hour: 7, minute: 30))
        #expect(request.upBy == .at(7, 30))
        #expect(request.name.isEmpty)
        #expect(request.weekdays.isEmpty)
    }

    @Test func anHourAloneIsOnTheHour() throws {
        #expect(try request(DateComponents(hour: 19)).upBy == .at(19))
    }

    @Test func theNameIsKeptWithoutItsSpaces() throws {
        #expect(try request(DateComponents(hour: 7), label: " Gym \n").name == "Gym")
    }

    @Test func withoutATimeThereIsNothingToSet() {
        #expect(throws: AlarmRequestError.noTime) { try request(DateComponents(minute: 30)) }
    }

    // MARK: - A day

    @Test func theDayItRingsNextIsFine() throws {
        // 7:00 is still to come today, and 4:00 is tomorrow's.
        #expect(try request(DateComponents(year: 2027, month: 3, day: 10, hour: 7)).weekdays.isEmpty)
        #expect(try request(DateComponents(year: 2027, month: 3, day: 11, hour: 4)).weekdays.isEmpty)
    }

    @Test func aLaterDayIsRefused() {
        #expect(throws: AlarmRequestError.notTheNextTime(.at(7))) {
            try request(DateComponents(year: 2027, month: 3, day: 12, hour: 7))
        }
        // Tomorrow at 7:00 would ring today.
        #expect(throws: AlarmRequestError.notTheNextTime(.at(7))) {
            try request(DateComponents(year: 2027, month: 3, day: 11, hour: 7))
        }
    }

    // MARK: - Repeating

    @Test func everyDayIsAllSeven() throws {
        #expect(try request(DateComponents(hour: 7), repeating: .daily(calendar: calendar)).weekdays == .everyDay)
    }

    @Test func daysOfTheWeekAreKept() throws {
        let workdays: [Calendar.RecurrenceRule.Weekday] = [.every(.monday), .every(.tuesday), .every(.wednesday), .every(.thursday), .every(.friday)]
        #expect(try request(DateComponents(hour: 7), repeating: .weekly(calendar: calendar, weekdays: workdays)).weekdays == .workdays)
        // Siri can also say it as every day, on these days.
        let weekend: [Calendar.RecurrenceRule.Weekday] = [.every(.saturday), .every(.sunday)]
        #expect(try request(DateComponents(hour: 7), repeating: .daily(calendar: calendar, weekdays: weekend)).weekdays == [.saturday, .sunday])
    }

    @Test func everyWeekIsTheDayItRingsFirst() throws {
        #expect(try request(DateComponents(hour: 7), repeating: .weekly(calendar: calendar)).weekdays == [.wednesday])
        #expect(try request(DateComponents(hour: 4), repeating: .weekly(calendar: calendar)).weekdays == [.thursday])
    }

    /// A day that comes with it doesn't matter when it repeats.
    @Test func aRepeatingOneCanNameALaterDay() throws {
        let friday = DateComponents(year: 2027, month: 3, day: 12, hour: 7)
        #expect(try request(friday, repeating: .weekly(calendar: calendar, weekdays: [.every(.friday)])).weekdays == [.friday])
    }

    @Test(arguments: [
        .monthly(calendar: .dublin),
        .yearly(calendar: .dublin),
        .weekly(calendar: .dublin, interval: 2, weekdays: [.every(.monday)]),
        .daily(calendar: .dublin, interval: 3),
        .weekly(calendar: .dublin, weekdays: [.nth(1, .monday)])
    ] as [Calendar.RecurrenceRule])
    func otherWaysToRepeatAreRefused(rule: Calendar.RecurrenceRule) {
        #expect(throws: AlarmRequestError.repeatsAnotherWay) { try request(DateComponents(hour: 7), repeating: rule) }
    }
}
