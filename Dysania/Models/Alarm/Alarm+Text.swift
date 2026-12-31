import Foundation

extension Alarm {
    /// What to call it in a sentence: its name, or its time when it has none.
    var label: String {
        name.isEmpty ? upBy.text : name
    }

    var ringsText: String {
        let first = upBy.earlier(by: rings.first ?? 0).text
        return rings.count == 1 ? "1 ring at \(first)" : "\(rings.count) rings from \(first)"
    }

    func daysText(at now: Date, calendar: Calendar = .current) -> String {
        if isQuiet(at: now), let quietUntil, let next = nextUpBy(after: quietUntil, calendar: calendar) {
            let day = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.wide)
            return "Quiet until \(next.formatted(day))"
        }
        guard !weekdays.isEmpty else {
            guard let next = nextUpBy(after: now, calendar: calendar) else { return "Once" }
            return calendar.isDate(next, inSameDayAs: now) ? "Today" : "Tomorrow"
        }
        if weekdays.count == Weekday.allCases.count { return "Every day" }
        if weekdays == [.saturday, .sunday] { return "Weekends" }
        if weekdays == [.monday, .tuesday, .wednesday, .thursday, .friday] { return "Weekdays" }
        return Weekday.inCalendarOrder(of: calendar).filter(weekdays.contains).map(\.shortName).joined(separator: ", ")
    }
}
