@testable import Dysania
import Foundation

extension Alarm {
    /// Up by 7:00 with three rings, unless a test says otherwise.
    static func sample(
        id: UUID = UUID(),
        name: String = "",
        upBy: ClockTime = .at(7),
        weekdays: Set<Weekday> = [],
        plan: RingPlan = .severity(.mild),
        rings: [Int] = [10, 5, 0],
        turnedOnAt: Date?,
        quietUntil: Date? = nil
    ) -> Alarm {
        Alarm(
            id: id,
            name: name,
            upBy: upBy,
            weekdays: weekdays,
            plan: plan,
            rings: rings,
            turnedOnAt: turnedOnAt,
            quietUntil: quietUntil
        )
    }
}

extension ClockTime {
    static func at(_ hour: Int, _ minute: Int = 0) -> ClockTime {
        ClockTime(hour: hour, minute: minute)
    }
}

extension Set<Weekday> {
    static let everyDay = Set(Weekday.allCases)
    static let workdays: Set = [.monday, .tuesday, .wednesday, .thursday, .friday]
}
