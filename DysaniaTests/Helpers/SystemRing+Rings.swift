@testable import Dysania
import Foundation

extension SystemRing.Schedule {
    /// When iOS 27 first rings this, if it's asked at that moment. Checked against
    /// AlarmKit in the simulator: a time the clocks skip rings as many minutes past
    /// the next hour, and a time that comes twice rings the first time.
    func firstRing(askedAt moment: Date, calendar: Calendar) -> Date? {
        func next(_ time: ClockTime, _ weekday: Weekday?) -> Date? {
            calendar.nextDate(
                after: moment,
                matching: DateComponents(hour: time.hour, minute: time.minute, second: 0, weekday: weekday?.rawValue),
                matchingPolicy: .nextTimePreservingSmallerComponents
            )
        }
        return switch self {
        case let .once(time): next(time, nil)
        case let .weekly(time, days): days.compactMap { next(time, $0) }.min()
        case let .on(date): date > moment ? date : nil
        }
    }
}
