import Foundation

enum AlarmRequestError: Error, Equatable {
    case noTime
    /// Every month, every other week and the like. Dysania repeats on days of the week.
    case repeatsAnotherWay
    /// For a day after the next time it's that time. An alarm that rings once can't wait.
    case notTheNextTime(ClockTime)
}

/// What Siri was asked for, as an alarm Dysania can ring.
struct AlarmRequest: Equatable, Sendable {
    let upBy: ClockTime
    let name: String
    let weekdays: Set<Weekday>

    init(
        time: DateComponents,
        label: String?,
        recurrence: Calendar.RecurrenceRule?,
        now: Date,
        calendar: Calendar
    ) throws(AlarmRequestError) {
        guard let hour = time.hour else { throw .noTime }
        let upBy = ClockTime(hour: hour, minute: time.minute ?? 0)
        let next = calendar.nextDate(
            after: now, matching: DateComponents(hour: upBy.hour, minute: upBy.minute), matchingPolicy: .nextTime
        )

        if let recurrence {
            weekdays = try Self.weekdays(of: recurrence, next: next, calendar: calendar)
        } else {
            // "At 7 on Friday" would ring tomorrow, so it's better not set at all.
            if time.day != nil, let asked = calendar.date(from: time), let next, !calendar.isDate(asked, inSameDayAs: next) {
                throw .notTheNextTime(upBy)
            }
            weekdays = []
        }
        self.upBy = upBy
        name = (label ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func weekdays(
        of rule: Calendar.RecurrenceRule, next: Date?, calendar: Calendar
    ) throws(AlarmRequestError) -> Set<Weekday> {
        guard rule.interval == 1 else { throw .repeatsAnotherWay }
        var days: Set<Weekday> = []
        for day in rule.weekdays {
            // "The first Monday" is by the month.
            guard case let .every(weekday) = day else { throw .repeatsAnotherWay }
            days.insert(Weekday(weekday))
        }
        switch rule.frequency {
        case .daily:
            return days.isEmpty ? Set(Weekday.allCases) : days
        case .weekly:
            if !days.isEmpty { return days }
            // "Every week" with no day is the day it first rings.
            guard let next, let day = Weekday(rawValue: calendar.component(.weekday, from: next)) else {
                throw .repeatsAnotherWay
            }
            return [day]
        default:
            throw .repeatsAnotherWay
        }
    }
}

extension Weekday {
    init(_ weekday: Locale.Weekday) {
        self = switch weekday {
        case .sunday: .sunday
        case .monday: .monday
        case .tuesday: .tuesday
        case .wednesday: .wednesday
        case .thursday: .thursday
        case .friday: .friday
        case .saturday: .saturday
        @unknown default: .sunday
        }
    }

    var localeWeekday: Locale.Weekday {
        switch self {
        case .sunday: .sunday
        case .monday: .monday
        case .tuesday: .tuesday
        case .wednesday: .wednesday
        case .thursday: .thursday
        case .friday: .friday
        case .saturday: .saturday
        }
    }
}
