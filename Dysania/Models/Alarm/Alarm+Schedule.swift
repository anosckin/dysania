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

    /// From the first ring to the time to be up by, for the next time it rings. `nil`
    /// when there is no next time, or "I'm Up" has already ended this one.
    fileprivate func nextRings(after now: Date, calendar: Calendar) -> (dates: [Date], end: Date)? {
        guard !isQuiet(at: now), let end = nextUpBy(after: now, calendar: calendar) else { return nil }
        let dates = ringDates(before: end, calendar: calendar).map(\.date)
        return dates.isEmpty ? nil : (dates, end)
    }

    /// `nil` when nothing will ring any more.
    func nextRing(after now: Date, calendar: Calendar = .current) -> Date? {
        var start = max(now, quietUntil ?? now)
        // The second time is for one that has rung for the last time but isn't over yet.
        for _ in 1 ... 2 {
            guard let end = nextUpBy(after: start, calendar: calendar) else { return nil }
            if let ring = ringDates(before: end, calendar: calendar).first(where: { $0.date > start }) { return ring.date }
            start = end
        }
        return nil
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

    // MARK: - Skipping

    /// The time to be up by of the rings that can be skipped: the next ones, as long as
    /// none of them has gone off. `nil` for an alarm that rings once, is off or is
    /// quiet already, and for one that's part of the way through its rings.
    func skippableUpBy(at now: Date, calendar: Calendar = .current) -> Date? {
        guard !weekdays.isEmpty, !isQuiet(at: now), let end = nextUpBy(after: now, calendar: calendar) else { return nil }
        let dates = ringDates(before: end, calendar: calendar).map(\.date)
        if let first = dates.first, first > now { return end }
        // The last ring has gone off, but the time to be up by hasn't come. What's
        // next is another day's.
        guard dates.allSatisfy({ $0 <= now }) else { return nil }
        return nextUpBy(after: end, calendar: calendar)
    }

    /// The time to be up by of quiet rings that can be brought back. `nil` once the
    /// first of them would have gone off: back then, the alarm would start in the middle.
    func skippedUpBy(at now: Date, calendar: Calendar = .current) -> Date? {
        guard !weekdays.isEmpty, isQuiet(at: now), let quietUntil else { return nil }
        guard let first = ringDates(before: quietUntil, calendar: calendar).first, first.date > now else { return nil }
        return quietUntil
    }

    // MARK: - What iOS should have

    /// Every id iOS can know this alarm's rings by.
    var systemRingIds: [UUID] {
        rings.flatMap { [SystemRing.id(alarmId: id, name: name, ring: $0), SystemRing.id(alarmId: id, name: name, comebackOf: $0)] }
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
                    id: SystemRing.id(alarmId: id, name: name, ring: ring),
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
                id: SystemRing.id(alarmId: id, name: name, ring: ring),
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
            id: SystemRing.id(alarmId: id, name: name, comebackOf: ring),
            schedule: .on(comeback),
            title: title(for: ring)
        )
        return otherDays.isEmpty ? [single] : [single, weekly(on: otherDays)]
    }

    /// The name comes last, so a long one is cut off and not the time.
    private func title(for ring: Int) -> String {
        let title = ring == 0 ? String(localized: "Time to Be Up") : String(localized: "Be Up by \(upBy.text)")
        return name.isEmpty ? title : "\(title) · \(name)"
    }
}

extension [Alarm] {
    /// What being awake now ends: every alarm that has started ringing. One that hasn't
    /// stays on, even if it would start before these are over.
    private func active(at now: Date, calendar: Calendar) -> [(alarm: Alarm, dates: [Date], end: Date)] {
        compactMap { alarm in
            guard let next = alarm.nextRings(after: now, calendar: calendar), next.dates[0] <= now else { return nil }
            return (alarm, next.dates, next.end)
        }
    }

    /// Those alarms, changed so they stay quiet. One that repeats rings again the next time.
    func ended(at now: Date, calendar: Calendar = .current) -> [Alarm] {
        active(at: now, calendar: calendar).map { alarm, _, end in
            var alarm = alarm
            if alarm.weekdays.isEmpty {
                alarm.turnedOnAt = nil
            } else {
                alarm.quietUntil = end
            }
            return alarm
        }
    }

    /// How many rings that is.
    func ringsLeft(at now: Date, calendar: Calendar = .current) -> Int {
        active(at: now, calendar: calendar).reduce(0) { $0 + $1.dates.filter { $0 > now }.count }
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
