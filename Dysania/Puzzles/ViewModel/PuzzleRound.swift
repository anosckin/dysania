import Foundation
import Observation

/// The puzzle on the screen and how it's going. The quiz and trying one out both use it.
///
/// Everything takes the number of the puzzle it's about. The last one can still be tapped
/// while it slides out, and its answer must not count for the next.
@MainActor @Observable
final class PuzzleRound {
    enum Phase: Equatable {
        case solving
        case right
        /// Shows what was right. The next one takes a tap, and only after a moment, so
        /// guessing quickly gets nobody anywhere.
        case wrong(canGoOn: Bool)
    }

    private(set) var puzzle: Puzzle
    /// Goes up with every new puzzle, so each gets a fresh screen.
    private(set) var number = 1
    private(set) var phase = Phase.solving
    /// What went wrong. What to do has a line of its own, and this never replaces it.
    private(set) var message: String?
    private(set) var rights = 0
    private(set) var mistakes = 0

    private var maker: PuzzleMaker
    private var hint: String?
    private var hintTask: Task<Void, Never>?
    private let onSolved: () async -> Void
    private let pause: (Duration) async -> Void

    init(
        kind: PuzzleKind,
        pause: @escaping (Duration) async -> Void = { try? await Task.sleep(for: $0) },
        onSolved: @escaping () async -> Void
    ) {
        let maker = PuzzleMaker(kind: kind)
        self.maker = maker
        puzzle = maker.next()
        self.pause = pause
        self.onSolved = onSolved
    }

    var isWrong: Bool {
        if case .wrong = phase { return true }
        return false
    }

    /// The right answer stays in sight for a moment.
    func solve(_ number: Int) async {
        guard isSolving(number) else { return }
        phase = .right
        show(nil)
        rights += 1
        maker.solved()
        await onSolved()
    }

    /// A wrong answer.
    func miss(_ number: Int, _ message: String, typed: Int? = nil) async {
        guard isSolving(number) else { return }
        phase = .wrong(canGoOn: false)
        show(message)
        mistakes += 1
        maker.missed(with: typed)
        await pause(.seconds(2))
        phase = .wrong(canGoOn: true)
    }

    /// A mistake that the puzzle itself makes up for, so it carries on.
    func slip(_ number: Int, _ message: String) {
        guard isSolving(number) else { return }
        show(message)
        mistakes += 1
    }

    func say(_ number: Int, _ message: String?) {
        guard isSolving(number) else { return }
        show(message)
    }

    /// For what changes while the finger is still moving. A fast one goes through several
    /// in no time, so only one that stays true for a moment is shown.
    func hint(_ number: Int, _ message: String?) {
        guard isSolving(number), message != hint else { return }
        hint = message
        hintTask?.cancel()
        hintTask = Task {
            await pause(.milliseconds(400))
            guard !Task.isCancelled else { return }
            show(message)
        }
    }

    private func show(_ message: String?) {
        hintTask?.cancel()
        hint = message
        self.message = message
    }

    private func isSolving(_ number: Int) -> Bool {
        phase == .solving && self.number == number
    }

    func next() {
        guard phase != .solving, phase != .wrong(canGoOn: false) else { return }
        puzzle = maker.next()
        number += 1
        show(nil)
        phase = .solving
    }
}
