import Foundation

/// One ring as iOS has it now. `SystemRing` is how it should be.
struct ScheduledRing: Identifiable, Hashable, Sendable {
    let id: UUID
    /// `nil` when it's one the app never sets.
    let schedule: SystemRing.Schedule?
    let isRinging: Bool
}
