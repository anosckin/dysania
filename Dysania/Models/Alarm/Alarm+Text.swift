import Foundation

extension Alarm {
    /// What to call it in a sentence: its name, or its time when it has none.
    var label: String {
        name.isEmpty ? upBy.text : name
    }

    var ringsText: String {
        let first = upBy.earlier(by: rings.first ?? 0).text
        return rings.count == 1 ? String(localized: "1 ring at \(first)") : String(localized: "\(rings.count) rings from \(first)")
    }

    func daysText(at now: Date, calendar: Calendar = .current) -> String {
        if isQuiet(at: now), let quietUntil, let next = nextUpBy(after: quietUntil, calendar: calendar) {
            return String(localized: "Quiet until \(Self.day(of: next, calendar: calendar))")
        }
        guard !weekdays.isEmpty else {
            guard let next = nextUpBy(after: now, calendar: calendar) else { return String(localized: "Once") }
            return calendar.isDate(next, inSameDayAs: now) ? String(localized: "Today") : String(localized: "Tomorrow")
        }
        if weekdays.count == Weekday.allCases.count { return String(localized: "Every day") }
        if weekdays == [.saturday, .sunday] { return String(localized: "Weekends") }
        if weekdays == [.monday, .tuesday, .wednesday, .thursday, .friday] { return String(localized: "Weekdays") }
        return Weekday.inCalendarOrder(of: calendar).filter(weekdays.contains).map(\.shortName).joined(separator: ", ")
    }

    /// The day whose rings can be skipped, like "Friday".
    func skipDay(at now: Date, calendar: Calendar = .current) -> String? {
        skippableUpBy(at: now, calendar: calendar).map { Self.day(of: $0, calendar: calendar) }
    }

    /// The day whose rings were skipped and can still be brought back.
    func skippedDay(at now: Date, calendar: Calendar = .current) -> String? {
        skippedUpBy(at: now, calendar: calendar).map { Self.day(of: $0, calendar: calendar) }
    }

    /// What skipping does, for the question before it.
    func skipExplanation(at now: Date, calendar: Calendar = .current) -> String? {
        guard let skipped = skippableUpBy(at: now, calendar: calendar),
              let next = nextUpBy(after: skipped, calendar: calendar) else { return nil }
        let day = Self.day(of: skipped, calendar: calendar)
        let nextDay = Self.day(of: next, calendar: calendar)
        // Whole sentences, so each language can order them its own way.
        return nextDay == day
            ? String(localized: "\(label) won't ring on \(day). It rings again the \(day) after.")
            : String(localized: "\(label) won't ring on \(day). It rings again on \(nextDay).")
    }

    private static func day(of date: Date, calendar: Calendar) -> String {
        date.formatted(Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.wide))
    }
}
