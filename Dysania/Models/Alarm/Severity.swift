import Foundation

/// How hard it is to get up. Harder starts earlier and rings more often. The
/// raw values are what's saved.
enum Severity: String, CaseIterable, Sendable {
    case mild
    case moderate
    case severe

    var name: String {
        switch self {
        case .mild: "Mild"
        case .moderate: "Moderate"
        case .severe: "Severe"
        }
    }

    /// Minutes before the time to be up by. Never closer than five minutes:
    /// iOS has been seen ringing alarms late when they are packed together.
    var rings: [Int] {
        switch self {
        case .mild: [10, 5, 0]
        case .moderate: [30, 20, 10, 5, 0]
        case .severe: [60, 45, 30, 20, 15, 10, 5, 0]
        }
    }

    /// How many to solve to end it once it has started ringing.
    var problemCount: Int {
        switch self {
        case .mild: 1
        case .moderate: 2
        case .severe: 3
        }
    }
}
