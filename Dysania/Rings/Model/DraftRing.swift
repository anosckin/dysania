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

    /// The one at the time to be up by. It always rings, so it can't be changed or removed.
    var isUpBy: Bool {
        minutesBefore == 0
    }

    var leadText: String {
        if isTooLate { return String(localized: "After you have to be up") }
        if minutesBefore == 0 { return String(localized: "When you have to be up") }
        // A full hour is still 60 minutes, like on the wheel it's picked from.
        let units: Set<Duration.UnitsFormatStyle.Unit> = minutesBefore > 60 ? [.hours, .minutes] : [.minutes]
        let lead = Duration.seconds(minutesBefore * 60).formatted(.units(allowed: units, width: .abbreviated))
        return String(localized: "\(lead) before")
    }
}

extension [DraftRing] {
    init(_ rings: [Int]) {
        self = rings.map { DraftRing(minutesBefore: $0) }
    }

    /// First ring first.
    var minutesBefore: [Int] {
        map(\.minutesBefore)
    }

    /// Adds the ring, or changes it. Another one at the same time makes way.
    mutating func put(_ ring: DraftRing) {
        removeAll { $0.id == ring.id || $0.minutesBefore == ring.minutesBefore }
        append(ring)
        sort { $0.minutesBefore > $1.minutesBefore }
    }

    /// Leaves the one at the time to be up by.
    mutating func remove(_ ring: DraftRing) {
        removeAll { $0.id == ring.id && !$0.isUpBy }
    }

    /// Rings saved before it had to be there can be without it.
    mutating func addUpBy() {
        if !contains(where: \.isUpBy) { append(DraftRing(minutesBefore: 0)) }
    }

    /// A bit before the first one. If that's too far back, the earliest that isn't taken.
    func next(atMost limit: Int) -> DraftRing {
        let taken = Set(map(\.minutesBefore))
        let first = taken.max().map { $0 + 10 } ?? 0
        guard first > limit else { return DraftRing(minutesBefore: first) }
        let free = stride(from: limit, through: 0, by: -5).first { !taken.contains($0) }
        return DraftRing(minutesBefore: free ?? limit)
    }
}
