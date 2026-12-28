import Foundation

/// One ring as iOS has it now. `SystemRing` is how it should be.
struct ScheduledRing: Identifiable, Hashable, Sendable {
    let id: UUID
    /// `nil` when it's one the app never sets.
    let schedule: SystemRing.Schedule?
    let isRinging: Bool

    /// Like `SystemRing.isDue`, for a ring that came back after "I'm Up". By then the
    /// app wants the repeating one again, so nothing else says this one is still to come.
    func isDue(at now: Date) -> Bool {
        guard case let .on(date) = schedule else { return false }
        return date <= now && date > now.addingTimeInterval(-SystemRing.latest)
    }
}
