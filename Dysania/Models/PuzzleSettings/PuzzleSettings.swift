import Foundation

/// Which puzzles end an alarm and how many of them, for all alarms at once. It also
/// knows which kind this morning's is, so opening it again doesn't bring an easier one.
struct PuzzleSettings: Hashable, Sendable {
    static let amounts = 1 ... 10

    /// Off means "I'm Up" stops the rings with nothing to solve.
    var isOn: Bool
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
    /// How many are done since the puzzles were last opened.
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

    /// Stays with this morning's kind, or starts a new one with another kind than last time.
    /// How many to solve always starts over. One now and one after some more sleep doesn't
    /// mean that anyone is awake.
    ///
    /// With VoiceOver on, it's always one that can be solved without seeing it, even if that
    /// means another kind halfway through the morning. Nobody should be stuck with an alarm.
    mutating func open(at now: Date, isVoiceOverOn: Bool = false) -> PuzzleMorning {
        let choices = isVoiceOverOn ? kindsForVoiceOver : kinds
        if let lastKind, let startedAt, (kinds + choices).contains(lastKind), Self.isSameMorning(startedAt, now) {
            let amount = amount(for: lastKind)
            // All solved in one go, but the rings couldn't be stopped.
            guard solved < amount else { return PuzzleMorning(kind: lastKind, left: 0) }
            if choices.contains(lastKind) {
                solved = 0
                return PuzzleMorning(kind: lastKind, left: amount)
            }
        }
        let kind = choices.filter { $0 != lastKind }.randomElement() ?? choices[0]
        lastKind = kind
        startedAt = now
        solved = 0
        return PuzzleMorning(kind: kind, left: amount(for: kind))
    }

    /// Never empty. If they all need to be seen, it's one that isn't in the list.
    private var kindsForVoiceOver: [PuzzleKind] {
        let working = kinds.filter(\.worksWithVoiceOver)
        return working.isEmpty ? [.missingNumber] : working
    }

    mutating func solveOne() {
        solved += 1
    }

    /// The rings are off, so the next ones start over. Not once the last one is solved: if
    /// the rings can't be stopped, nothing has to be solved again.
    mutating func closeMorning() {
        startedAt = nil
    }

    mutating func setOn(_ isOn: Bool) {
        self.isOn = isOn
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
