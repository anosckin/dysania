import Foundation

/// How rings are set by hand.
enum RingMode: CaseIterable, Sendable {
    case minutes
    case times

    var name: String {
        switch self {
        case .minutes: "Minutes Before"
        case .times: "Clock Time"
        }
    }

    /// The furthest back a ring can be set, in minutes.
    var limit: Int {
        switch self {
        case .minutes: 60
        case .times: DraftRing.earliest
        }
    }
}
