import Foundation

/// What the app has said about the alarm volume. It can't see that volume, so
/// it says each of these once and never nags anyone who has already set it.
struct VolumeHints: Hashable, Sendable {
    /// The raw values are what's saved.
    enum Progress: String, Sendable {
        case waiting
        case showing
        case done
    }

    /// Pops up under the first alarm.
    var tip: Progress
    /// Asks if it was loud enough, after the first "I'm Up".
    var question: Progress
}
