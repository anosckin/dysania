import Foundation

/// How hard it is to get up. Harder rings more often. The raw values are what's
/// saved, and the order is the one they're offered in.
enum Severity: String, CaseIterable, Sendable {
    /// Called moderate before the rings were made shorter.
    case standard = "moderate"
    case mild
    case severe

    var name: String {
        switch self {
        case .standard: String(localized: "Standard")
        case .mild: String(localized: "Mild")
        case .severe: String(localized: "Severe")
        }
    }

    /// Minutes before the time to be up by. Never closer than five minutes:
    /// iOS has been seen ringing alarms late when they are packed together.
    /// Never over half an hour either, so waking up isn't dragged out.
    var rings: [Int] {
        switch self {
        // For not sleeping through it, not for feeling rested. In sleep labs, alarms that
        // keep coming hold people awake or in light sleep, where a sound wakes them most
        // easily (Ogawa and others, 2022). So as close together as iOS manages, and short.
        case .standard: [15, 10, 5, 0]
        case .mild: [10, 5, 0]
        case .severe: [30, 25, 20, 15, 10, 5, 0]
        }
    }

    /// Standard always stays, so there's something to pick that isn't a guess.
    var canBeRemoved: Bool {
        self != .standard
    }

    /// What it has rung before, like when it could take up to an hour. Alarms saved back
    /// then still have these.
    var formerRings: [[Int]] {
        switch self {
        case .standard: [[30, 20, 10, 5, 0], [30, 20, 10, 0]]
        case .mild: []
        case .severe: [[60, 45, 30, 20, 15, 10, 5, 0]]
        }
    }
}
