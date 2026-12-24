import Foundation

/// Rings with a name, to use again on any alarm.
struct RingConfig: Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    /// Minutes before the time to be up by, first ring first.
    var rings: [Int]

    enum Field: Sendable {
        case name
    }
}
