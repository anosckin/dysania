@testable import Dysania
import Foundation
import Testing

struct WeekdayTests {
    @Test func rawValuesAreTheCalendars() {
        // 14 March 2027 is a Sunday.
        for (offset, day) in Weekday.allCases.enumerated() {
            let date = Calendar.dublin.at(3, 14 + offset, 12)
            #expect(Calendar.dublin.component(.weekday, from: date) == day.rawValue)
        }
    }

    @Test func namesStartOnSunday() {
        #expect(Weekday.allCases.map(\.name) == Calendar.current.weekdaySymbols)
        #expect(Weekday.allCases.map(\.shortName) == Calendar.current.shortWeekdaySymbols)
        #expect(Weekday.allCases.map(\.initial) == Calendar.current.veryShortWeekdaySymbols)
    }

    @Test func theDayBeforeGoesAroundTheWeek() {
        #expect(Weekday.monday.dayBefore == .sunday)
        #expect(Weekday.sunday.dayBefore == .saturday)
        #expect(Set(Weekday.allCases.map(\.dayBefore)) == .everyDay)
    }

    @Test(arguments: [(1, Weekday.sunday, Weekday.saturday), (2, .monday, .sunday), (7, .saturday, .friday)])
    func theWeekStartsWhereTheCalendarDoes(firstWeekday: Int, first: Weekday, last: Weekday) {
        var calendar = Calendar.dublin
        calendar.firstWeekday = firstWeekday
        let days = Weekday.inCalendarOrder(of: calendar)
        #expect(days.first == first)
        #expect(days.last == last)
        #expect(days.dropFirst().map(\.dayBefore) == days.dropLast())
    }
}
