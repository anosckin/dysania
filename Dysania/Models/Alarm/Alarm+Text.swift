import Foundation

extension Alarm {
    var ringsText: String {
        let first = upBy.earlier(by: rings.first ?? 0).text
        return rings.count == 1 ? "1 ring at \(first)" : "\(rings.count) rings from \(first)"
    }

    func daysText(at now: Date) -> String {
        if isQuiet(at: now), let quietUntil, let next = nextUpBy(after: quietUntil) {
            return "Quiet until \(next.formatted(.dateTime.weekday(.wide)))"
        }
        guard !weekdays.isEmpty else {
            guard let next = nextUpBy(after: now) else { return "Once" }
            return Calendar.current.isDate(next, inSameDayAs: now) ? "Today" : "Tomorrow"
        }
        if weekdays.count == Weekday.allCases.count { return "Every day" }
        if weekdays == [.saturday, .sunday] { return "Weekends" }
        if weekdays == [.monday, .tuesday, .wednesday, .thursday, .friday] { return "Weekdays" }
        return Weekday.inCalendarOrder.filter(weekdays.contains).map(\.shortName).joined(separator: ", ")
    }
}
