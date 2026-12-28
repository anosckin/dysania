import Foundation

/// Raw values match `Calendar`, where Sunday is 1.
enum Weekday: Int, CaseIterable, Identifiable, Sendable {
    case sunday = 1
    case monday
    case tuesday
    case wednesday
    case thursday
    case friday
    case saturday

    var id: Int {
        rawValue
    }

    var name: String {
        Calendar.current.weekdaySymbols[rawValue - 1]
    }

    var shortName: String {
        Calendar.current.shortWeekdaySymbols[rawValue - 1]
    }

    var initial: String {
        Calendar.current.veryShortWeekdaySymbols[rawValue - 1]
    }

    var dayBefore: Weekday {
        Weekday(rawValue: self == .sunday ? 7 : rawValue - 1) ?? self
    }

    /// Starts on the day the calendar does.
    static func inCalendarOrder(of calendar: Calendar = .current) -> [Weekday] {
        let first = calendar.firstWeekday
        return allCases.sorted { ($0.rawValue - first + 7) % 7 < ($1.rawValue - first + 7) % 7 }
    }
}
