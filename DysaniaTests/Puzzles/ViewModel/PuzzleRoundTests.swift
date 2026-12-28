@testable import Dysania
import Foundation
import Testing

@MainActor
struct PuzzleRoundTests {
    private func round(
        _ kind: PuzzleKind = .missingNumber,
        pause: @escaping (Duration) async -> Void = { _ in },
        onSolved: @escaping () async -> Void = {}
    ) -> PuzzleRound {
        PuzzleRound(kind: kind, pause: pause, onSolved: onSolved)
    }

    @Test func aRightAnswerCountsOnce() async {
        var solved = 0
        let round = round(onSolved: { solved += 1 })
        await round.solve(1)
        await round.solve(1)
        #expect(solved == 1 && round.rights == 1 && round.phase == .right)
        round.next()
        #expect(round.phase == .solving && round.number == 2)
    }

    /// The next one takes a tap, after two seconds with the right answer in sight.
    @Test func aMistakeHasToBeSeen() async {
        var waited: [Duration] = []
        weak var weakRound: PuzzleRound?
        let round = round(pause: { duration in
            waited.append(duration)
            #expect(weakRound?.phase == .wrong(canGoOn: false))
            weakRound?.next()
            #expect(weakRound?.number == 1)
        }, onSolved: { Issue.record("It was solved") })
        weakRound = round
        await round.miss(1, "It was 7, not 8.", typed: 8)
        #expect(waited == [.seconds(2)])
        #expect(round.isWrong && round.mistakes == 1 && round.message == "It was 7, not 8.")
        // Too late to change the answer.
        await round.solve(1)
        #expect(round.phase == .wrong(canGoOn: true))
        round.next()
        #expect(round.number == 2 && round.message == nil && !round.isWrong)
    }

    @Test func aSlipDoesntEndThePuzzle() {
        let round = round(.numbersAndLetters)
        round.slip(1, "Not K.")
        #expect(round.phase == .solving && round.mistakes == 1 && round.message == "Not K.")
        round.say(1, nil)
        #expect(round.message == nil && round.mistakes == 1)
        round.next()
        #expect(round.number == 1)
    }

    @Test func theSameNumberIsNeverRightNextTime() async {
        let round = round()
        for _ in 0 ..< 200 {
            guard case let .missingNumber(puzzle) = round.puzzle else { Issue.record("Another kind"); return }
            if round.number > 1 { #expect(puzzle.answer != 7) }
            if puzzle.answer == 7 { await round.solve(round.number) } else { await round.miss(round.number, "", typed: 7) }
            round.next()
        }
        #expect(round.rights <= 1)
    }

    /// Check pressed over and over. The last puzzle can still be tapped while it slides out.
    @Test func thePuzzleBeforeDoesntCount() async {
        var solved = 0
        let round = round(onSolved: { solved += 1 })
        await round.solve(1)
        round.next()
        await round.solve(1)
        await round.miss(1, "Too late")
        round.slip(1, "Too late")
        round.say(1, "Too late")
        #expect(solved == 1 && round.phase == .solving && round.mistakes == 0 && round.message == nil)
        await round.solve(2)
        #expect(solved == 2)
    }
}
