import Foundation

/// A ring while it's being set by hand. It has an id of its own, because two of
/// them can be at the same time until they're saved.
struct DraftRing: Identifiable, Hashable, Sendable {
    /// Further back than this is taken as a time after the one to be up by.
    static let earliest = 12 * 60

    let id = UUID()
    var minutesBefore: Int

    var isTooLate: Bool {
        minutesBefore > Self.earliest
    }

    var leadText: String {
        if isTooLate { return "After you have to be up" }
        if minutesBefore == 0 { return "When you have to be up" }
        let lead = Duration.seconds(minutesBefore * 60)
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
        return "\(lead) before"
    }
}

extension [DraftRing] {
    init(_ rings: [Int]) {
        self = rings.map { DraftRing(minutesBefore: $0) }
    }

    /// First ring first, and two at the same time are one ring.
    var rings: [Int] {
        Set(map(\.minutesBefore)).sorted(by: >)
    }

    var isValid: Bool {
        !isEmpty && !contains(where: \.isTooLate)
    }

    /// A bit before the first one, to have a time that isn't taken.
    var next: DraftRing {
        let first = filter { !$0.isTooLate }.map(\.minutesBefore).max()
        return DraftRing(minutesBefore: Swift.min(first.map { $0 + 10 } ?? 0, DraftRing.earliest))
    }
}
