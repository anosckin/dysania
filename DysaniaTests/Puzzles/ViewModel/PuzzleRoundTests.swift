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

    /// Drawing fast goes from one hint to the next. Only the one it stops at is shown.
    @Test func aHintIsOnlyShownOnceItLasts() async throws {
        var waiting: [CheckedContinuation<Void, Never>] = []
        let round = round(.oneLine, pause: { duration in
            #expect(duration == .milliseconds(400))
            await withCheckedContinuation { waiting.append($0) }
        })
        func wait(for count: Int) async throws {
            try await eventually("hint \(count)") { waiting.count == count }
        }
        round.hint(1, "2 comes before 3.")
        try await wait(for: 1)
        round.hint(1, "4 squares are still empty.")
        // The same one again doesn't start the wait over.
        round.hint(1, "4 squares are still empty.")
        try await wait(for: 2)
        waiting[0].resume()
        for _ in 0 ..< 20 { await Task.yield() }
        #expect(round.message == nil)
        waiting[1].resume()
        try await eventually("the hint") { round.message == "4 squares are still empty." }

        // Going back, and then on again before that shows, leaves it as it is.
        round.hint(1, nil)
        try await wait(for: 3)
        round.hint(1, "4 squares are still empty.")
        try await wait(for: 4)
        waiting[2].resume()
        for _ in 0 ..< 20 { await Task.yield() }
        #expect(round.message == "4 squares are still empty.")

        // Reset clears it at once, and nothing that was on its way comes after.
        round.say(1, nil)
        waiting[3].resume()
        for _ in 0 ..< 20 { await Task.yield() }
        #expect(round.message == nil && round.mistakes == 0)
    }

    @Test func aHintDoesntComeAfterThePuzzleIsSolved() async throws {
        var waiting: CheckedContinuation<Void, Never>?
        let round = round(.oneLine, pause: { _ in await withCheckedContinuation { waiting = $0 } })
        round.hint(1, "2 comes before 3.")
        try await eventually("the wait") { waiting != nil }
        await round.solve(1)
        round.next()
        waiting?.resume()
        for _ in 0 ..< 20 { await Task.yield() }
        #expect(round.message == nil)
        round.hint(1, "Too late")
        #expect(round.message == nil)
    }

    /// What has to be remembered is gone for a moment before it's asked for.
    @Test func whatIsRememberedIsHiddenBeforeItsAskedFor() async {
        var waited: [Duration] = []
        weak var weakRound: PuzzleRound?
        let round = round(.rememberSquares, pause: { duration in
            waited.append(duration)
            #expect(weakRound?.memory == .hidden)
        })
        weakRound = round
        #expect(round.memory == .showing)
        await round.hide(1, for: .seconds(1))
        #expect(round.memory == .asked)
        // Only once. It doesn't go out of sight again while it's being answered.
        await round.hide(1, for: .seconds(1))
        #expect(waited == [.seconds(1)] && round.memory == .asked)
        await round.solve(1)
        round.next()
        #expect(round.memory == .showing)
    }

    @Test func thePuzzleBeforeCantHideTheNext() async {
        let round = round(.rememberNumbers)
        await round.solve(1)
        round.next()
        await round.hide(1, for: .seconds(1))
        #expect(round.memory == .showing)
    }

    /// Which Side has nothing to see before each circle, also before the first.
    @Test func aCircleComesAfterAGap() async {
        var waited: [Duration] = []
        let round = round(.whichSide, pause: { waited.append($0) })
        #expect(round.isHidden)
        await round.unhide(1, after: .milliseconds(300))
        #expect(!round.isHidden && waited == [.milliseconds(300)])
        round.hide(1)
        #expect(round.isHidden)
        await round.unhide(1, after: .milliseconds(400))
        #expect(!round.isHidden)
        await round.miss(1, "It was this side. Start over.")
        round.next()
        #expect(round.isHidden)
    }

    /// The last circle stays where it was once the puzzle is over.
    @Test func nothingComesBackOnceThePuzzleIsOver() async {
        let round = round(.whichSide)
        await round.unhide(1, after: .milliseconds(300))
        round.hide(1)
        await round.solve(1)
        await round.unhide(1, after: .milliseconds(300))
        #expect(round.isHidden)
        #expect(!self.round().isHidden)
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
