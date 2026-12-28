import Foundation

/// Fixed places to read the time in, so nothing depends on where the tests run.
extension Calendar {
    /// The clocks go from 1:00 to 2:00 on 28 March 2027, and from 2:00 back to
    /// 1:00 on 31 October.
    static let dublin = place("Europe/Dublin")
    static let tokyo = place("Asia/Tokyo")
    static let newYork = place("America/New_York")

    private static func place(_ timeZone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZone)!
        calendar.firstWeekday = 2
        return calendar
    }

    /// In 2027. March starts on a Monday.
    func at(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0, _ second: Int = 0) -> Date {
        date(from: DateComponents(year: 2027, month: month, day: day, hour: hour, minute: minute, second: second))!
    }

    /// The other time a clock shows this on the night it goes back.
    func secondTime(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        at(month, day, hour, minute).addingTimeInterval(60 * 60)
    }
}
