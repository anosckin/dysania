import Foundation

extension Alarm {
    /// `false` too for an alarm that rang once and is done.
    func isOn(at now: Date, calendar: Calendar = .current) -> Bool {
        weekdays.isEmpty ? nextUpBy(after: now, calendar: calendar) != nil : turnedOnAt != nil
    }

    func isQuiet(at now: Date) -> Bool {
        quietUntil.map { $0 > now } ?? false
    }

    /// `nil` when there's nothing left to be up by.
    func nextUpBy(after now: Date, calendar: Calendar = .current) -> Date? {
        guard let turnedOnAt else { return nil }
        guard !weekdays.isEmpty else {
            return upBy.next(after: turnedOnAt, calendar: calendar).flatMap { $0 > now ? $0 : nil }
        }
        return weekdays.compactMap { upBy.next(after: now, on: $0, calendar: calendar) }.min()
    }

    /// `nil` unless it's about to start ringing or already has.
    func wakeUp(at now: Date, calendar: Calendar = .current) -> WakeUp? {
        guard !isQuiet(at: now), let end = nextUpBy(after: now, calendar: calendar) else { return nil }
        let dates = ringDates(before: end, calendar: calendar).map(\.date)
        guard let first = dates.first, now >= first.earlier(by: WakeUp.headStart) else { return nil }
        let left = dates.filter { $0 > now }
        guard !left.isEmpty else { return nil }
        return WakeUp(alarmId: id, upBy: upBy, ringsLeft: left, hasRung: left.count < dates.count)
    }

    /// Part of the way through its rings. It can't be changed then, and only
    /// "I'm Up" ends it.
    func isActive(at now: Date, calendar: Calendar = .current) -> Bool {
        wakeUp(at: now, calendar: calendar)?.hasRung ?? false
    }

    /// The rings that lead up to that time, soonest first. Each is looked up on the
    /// clock, because that's all iOS is told. Counting back the minutes is an hour off
    /// when the clocks change in between.
    private func ringDates(before end: Date, calendar: Calendar) -> [(ring: Int, date: Date)] {
        guard let turnedOnAt else { return [] }
        // An alarm set for ten minutes from now skipped its early rings. They don't
        // count, so a mistake can still be undone. No ring is more than 12 hours
        // before the end, so from 18 hours before it each time comes only once.
        let start = max(turnedOnAt, end.addingTimeInterval(-18 * 60 * 60))
        return rings.compactMap { ring in
            guard let date = upBy.earlier(by: ring).next(after: start, calendar: calendar), date <= end else { return nil }
            return (ring, date)
        }
        .sorted { $0.date < $1.date }
    }

    // MARK: - What iOS should have

    /// Every id iOS can know this alarm's rings by.
    var systemRingIds: [UUID] {
        rings.flatMap { [SystemRing.id(alarmId: id, ring: $0), SystemRing.id(alarmId: id, comebackOf: $0)] }
    }

    func systemRings(at now: Date, calendar: Calendar = .current) -> [SystemRing] {
        guard let turnedOnAt else { return [] }
        if weekdays.isEmpty {
            guard let end = upBy.next(after: turnedOnAt, calendar: calendar) else { return [] }
            return onceRings(before: end, at: now, calendar: calendar)
        }
        return rings.flatMap { weeklyRings(for: $0, at: now, calendar: calendar) }
    }

    private func onceRings(before end: Date, at now: Date, calendar: Calendar) -> [SystemRing] {
        ringDates(before: end, calendar: calendar)
            .filter { $0.date > now.addingTimeInterval(-SystemRing.latest) }
            .map { ring, date in
                SystemRing(
                    id: SystemRing.id(alarmId: id, ring: ring),
                    schedule: .once(upBy.earlier(by: ring)),
                    title: title(for: ring),
                    isDue: date <= now
                )
            }
    }

    /// iOS can't skip one day of a repeating alarm. So a ring that has to stay
    /// quiet today leaves today's weekday out, and comes back next week as an
    /// alarm of its own. The next sync after the quiet turns it back into one.
    private func weeklyRings(for ring: Int, at now: Date, calendar: Calendar) -> [SystemRing] {
        let time = upBy.earlier(by: ring)
        let isDayBefore = ring > upBy.minutesAfterMidnight
        let days = isDayBefore ? Set(weekdays.map(\.dayBefore)) : weekdays

        func weekly(on days: Set<Weekday>) -> SystemRing {
            SystemRing(
                id: SystemRing.id(alarmId: id, ring: ring),
                schedule: .weekly(time, days),
                title: title(for: ring)
            )
        }

        let next = days
            .compactMap { day in time.next(after: now, on: day, calendar: calendar).map { (day: day, date: $0) } }
            .min { $0.date < $1.date }
        guard let quietUntil, let next, next.date <= quietUntil,
              let comeback = time.next(after: next.date, on: next.day, calendar: calendar)
        else {
            return [weekly(on: days)]
        }

        let otherDays = days.subtracting([next.day])
        let single = SystemRing(
            id: SystemRing.id(alarmId: id, comebackOf: ring),
            schedule: .on(comeback),
            title: title(for: ring)
        )
        return otherDays.isEmpty ? [single] : [single, weekly(on: otherDays)]
    }

    private func title(for ring: Int) -> String {
        ring == 0 ? "Time to Be Up" : "Be Up by \(upBy.text)"
    }
}

private extension ClockTime {
    /// When it rings if iOS is asked at that moment. On the night the clocks skip an
    /// hour, iOS keeps the minutes: 1:20 rings at 2:20.
    func next(after date: Date, calendar: Calendar) -> Date? {
        next(after: date, weekday: nil, calendar: calendar)
    }

    /// iOS already has a repeating ring from before the clocks skipped an hour, so
    /// this looks from an hour ago too. From 2:00 on, 1:20 would be next week's.
    func next(after date: Date, on day: Weekday, calendar: Calendar) -> Date? {
        [date.addingTimeInterval(-60 * 60), date]
            .compactMap { next(after: $0, weekday: day.rawValue, calendar: calendar) }
            .first { $0 > date }
    }

    private func next(after date: Date, weekday: Int?, calendar: Calendar) -> Date? {
        calendar.nextDate(
            after: date,
            matching: DateComponents(hour: hour, minute: minute, second: 0, weekday: weekday),
            matchingPolicy: .nextTimePreservingSmallerComponents
        )
    }
}

private extension Date {
    func earlier(by minutes: Int) -> Date {
        addingTimeInterval(TimeInterval(-minutes * 60))
    }
}
