import Foundation

/// An alarm that is about to ring, or is part of the way through its rings.
struct WakeUp: Hashable, Sendable {
    /// Minutes before the first ring that "I'm Up" shows, for waking up early.
    static let headStart = 60

    let alarmId: UUID
    let upBy: ClockTime
    /// Never empty, soonest first.
    let ringsLeft: [Date]
    /// From here on it takes more than a tap to end it.
    let hasRung: Bool

    var ringsLeftText: String {
        let next = ringsLeft[0].formatted(date: .omitted, time: .shortened)
        return ringsLeft.count == 1
            ? String(localized: "1 ring left, at \(next)")
            : String(localized: "\(ringsLeft.count) rings left, next at \(next)")
    }
}
