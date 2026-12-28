import Foundation

/// A time on the clock. 7:00 stays 7:00 when the user travels.
struct ClockTime: Hashable, Sendable {
    private static let day = 24 * 60
    /// 1 January 2001. No time zone changed its clocks around then, so it has every
    /// time. Today, one can be skipped and turn into another.
    private static let ordinaryDay = Date(timeIntervalSinceReferenceDate: 0)

    private(set) var minutesAfterMidnight: Int

    /// Wraps around, so ten minutes before midnight is a time too.
    init(minutesAfterMidnight: Int) {
        self.minutesAfterMidnight = (minutesAfterMidnight % Self.day + Self.day) % Self.day
    }

    init(hour: Int, minute: Int) {
        self.init(minutesAfterMidnight: hour * 60 + minute)
    }

    var hour: Int {
        minutesAfterMidnight / 60
    }

    var minute: Int {
        minutesAfterMidnight % 60
    }

    /// Date pickers work with a `Date`, but only its hour and minute mean anything here.
    var date: Date {
        get {
            let day = Self.ordinaryDay
            return Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        }
        set {
            let parts = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            self = ClockTime(hour: parts.hour ?? hour, minute: parts.minute ?? minute)
        }
    }

    var text: String {
        date.formatted(date: .omitted, time: .shortened)
    }

    func earlier(by minutes: Int) -> ClockTime {
        ClockTime(minutesAfterMidnight: minutesAfterMidnight - minutes)
    }

    /// How long before the other time this is, going back past midnight if needed.
    func minutes(before other: ClockTime) -> Int {
        ClockTime(minutesAfterMidnight: other.minutesAfterMidnight - minutesAfterMidnight).minutesAfterMidnight
    }
}
