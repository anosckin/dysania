import Foundation

/// Rings being set by hand, and how. The mode and the open wheel are kept with the
/// rings and not in the view, because a form's sections keep their state after they
/// are gone. This way a new set of rings always starts fresh.
struct RingSetup: Hashable, Sendable {
    var rings: [DraftRing]
    var mode: RingMode {
        didSet {
            if mode != oldValue { openRing = nil }
        }
    }

    /// The ring on the wheel. A copy, so closing the wheel leaves the list as it was.
    var openRing: DraftRing?

    init(_ rings: [Int]) {
        self.rings = [DraftRing](rings)
        // Clock times go further back than the minutes do.
        mode = rings.contains { $0 > RingMode.minutes.limit } ? .times : .minutes
    }

    var isAdding: Bool {
        guard let openRing else { return false }
        return !rings.contains { $0.id == openRing.id }
    }
}
