import Foundation

/// The tip that says an alarm can be added by asking Siri. It keeps coming back
/// until that's been done once: closing it only puts it away for a week.
struct SiriTip: Hashable, Sendable {
    static let rest: TimeInterval = 7 * 24 * 60 * 60

    /// The last time it was closed.
    var closedAt: Date?
    /// An alarm was added through Siri. Whoever did that knows.
    var wasUsed: Bool

    func isShowing(at now: Date) -> Bool {
        guard !wasUsed else { return false }
        guard let closedAt else { return true }
        return now.timeIntervalSince(closedAt) > Self.rest
    }
}
