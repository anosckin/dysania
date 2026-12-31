import Foundation

/// Which puzzles end an alarm and how many of them, for all alarms at once. It also
/// knows how far this morning is, so closing the app doesn't start it over.
struct PuzzleSettings: Hashable, Sendable {
    static let amounts = 1 ... 10

    /// Never empty, in the order they were added.
    var kinds: [PuzzleKind]
    /// How many to solve, unless the kind has its own.
    var amount: Int
    /// Only for the kinds that don't follow `amount`.
    var ownAmounts: [PuzzleKind: Int]
    /// The last one that came up.
    var lastKind: PuzzleKind?
    /// When this morning's were first opened. `nil` once the rings are off.
    var startedAt: Date?
    /// How many of this morning's are done.
    var solved: Int
}

/// What's left to solve now.
struct PuzzleMorning: Hashable, Sendable {
    let kind: PuzzleKind
    let left: Int
}

extension PuzzleSettings {
    /// No ring is more than 12 hours before the time to be up by. Anything older was
    /// never finished and belongs to another day.
    private static let longestMorning: TimeInterval = 12 * 60 * 60

    static func isSameMorning(_ one: Date, _ other: Date) -> Bool {
        abs(one.timeIntervalSince(other)) < longestMorning
    }

    func amount(for kind: PuzzleKind) -> Int {
        ownAmounts[kind] ?? amount
    }

    /// Carries on with this morning's, or starts a new one with another kind than last time.
    mutating func open(at now: Date) -> PuzzleMorning {
        if let lastKind, let startedAt, kinds.contains(lastKind), Self.isSameMorning(startedAt, now) {
            return PuzzleMorning(kind: lastKind, left: max(0, amount(for: lastKind) - solved))
        }
        let kind = kinds.filter { $0 != lastKind }.randomElement() ?? kinds[0]
        lastKind = kind
        startedAt = now
        solved = 0
        return PuzzleMorning(kind: kind, left: amount(for: kind))
    }

    mutating func solveOne() {
        solved += 1
    }

    /// The rings are off, so the next ones start over. Not once the last one is solved: if
    /// the rings can't be stopped, nothing has to be solved again.
    mutating func closeMorning() {
        startedAt = nil
    }

    mutating func setAmount(_ amount: Int) {
        self.amount = amount
        // What was solved counted toward the old amount.
        closeMorning()
    }

    /// With `nil` it follows `amount` again.
    mutating func setOwnAmount(_ kind: PuzzleKind, _ amount: Int?) {
        guard kinds.contains(kind) else { return }
        ownAmounts[kind] = amount
        closeMorning()
    }

    mutating func add(_ kind: PuzzleKind) {
        guard !kinds.contains(kind) else { return }
        kinds.append(kind)
    }

    /// The last one stays, or there would be nothing to solve.
    mutating func remove(_ kind: PuzzleKind) {
        guard kinds != [kind] else { return }
        kinds.removeAll { $0 == kind }
        // Added again later, it starts out like the others.
        ownAmounts[kind] = nil
    }
}
