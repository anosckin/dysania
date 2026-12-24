import Foundation

/// Where an alarm's rings come from.
enum RingPlan: Hashable, Sendable {
    case severity(Severity)
    case config(id: UUID)
    /// Set by hand, for this alarm only.
    case custom
}
