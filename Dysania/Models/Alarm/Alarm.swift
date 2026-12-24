import Foundation

/// A time to be up by, and the rings that lead up to it.
struct Alarm: Identifiable, Hashable, Sendable {
    let id: UUID
    var upBy: ClockTime
    /// Empty rings once, the next time it's that time.
    var weekdays: Set<Weekday>
    var plan: RingPlan
    /// Minutes before `upBy`, first ring first. Kept here even when they come
    /// from a config, so what rings never depends on finding something else.
    var rings: [Int]
    /// `nil` while it's off. A date and not a flag, because an alarm that rings
    /// once is over after the first `upBy` that follows it.
    var turnedOnAt: Date?
    /// Set by "I'm Up". Nothing rings until then, and a repeating alarm carries
    /// on after it.
    var quietUntil: Date?

    /// A config or custom rings don't say how hard it is to get up, so they get
    /// the middle amount.
    var problemCount: Int {
        if case let .severity(severity) = plan { return severity.problemCount }
        return Severity.moderate.problemCount
    }

    enum Field: Sendable {
        case upBy
        case configId
    }
}
