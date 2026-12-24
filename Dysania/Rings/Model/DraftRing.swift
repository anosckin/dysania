import Foundation

/// A ring while it's being set by hand. It has an id of its own, so it's still the
/// same ring when its time changes.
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

    /// First ring first.
    var rings: [Int] {
        map(\.minutesBefore)
    }

    /// Adds the ring, or changes it. Another one at the same time makes way.
    mutating func put(_ ring: DraftRing) {
        removeAll { $0.id == ring.id || $0.minutesBefore == ring.minutesBefore }
        append(ring)
        sort { $0.minutesBefore > $1.minutesBefore }
    }

    /// A bit before the first one, to have a time that isn't taken.
    var next: DraftRing {
        let first = map(\.minutesBefore).max()
        return DraftRing(minutesBefore: Swift.min(first.map { $0 + 10 } ?? 0, DraftRing.earliest))
    }
}
