import CoreData
@testable import Dysania
import Foundation
import Testing

/// Which puzzle comes up, and how many are left. It's 10 March in Dublin.
@Suite(.timeLimit(.minutes(1)))
struct PuzzleSettingsRepositoryTests {
    private let calendar = Calendar.dublin
    private let local: LocalDataSource
    private let puzzles: PuzzleSettingsRepository

    init() {
        local = LocalDataSource(stack: CoreDataStack(inMemory: true))
        puzzles = .live(local: local)
    }

    private func start(_ kinds: [PuzzleKind], amount: Int = 3) async throws {
        try await local.updateSingleton(PuzzleSettings.self) { settings in
            settings.kinds = kinds
            settings.amount = amount
        }
    }

    private func now() async throws -> PuzzleSettings? {
        var stream = await puzzles.settingsStream().makeAsyncIterator()
        return try await stream.next()
    }

    private func solveAll() async throws {
        for _ in 0 ..< 3 { try await puzzles.solveOne() }
        try await puzzles.closeMorning()
    }

    // MARK: - Which ones

    @Test func thereAreThreeToStartWith() async throws {
        #expect(try await now() == .defaultValue)
        #expect(PuzzleSettings.defaultValue.kinds == [.missingNumber, .movingDots, .rememberNumbers])
        #expect(PuzzleSettings.amounts.contains(PuzzleSettings.defaultValue.amount))
    }

    @Test func theyreOnUntilTurnedOff() async throws {
        #expect(try await puzzles.fetch().isOn)
        try await puzzles.setOn(false)
        #expect(try await puzzles.fetch().isOn == false)
        #expect(try await now()?.kinds == PuzzleSettings.defaultValue.kinds)
        try await puzzles.setOn(true)
        #expect(try await puzzles.fetch() == .defaultValue)
    }

    @Test func aNewOneGoesToTheEndOnce() async throws {
        try await puzzles.add(.oneLine)
        try await puzzles.add(.oneLine)
        #expect(try await now()?.kinds == [.missingNumber, .movingDots, .rememberNumbers, .oneLine])
    }

    @Test func theLastOneStays() async throws {
        try await start([.oneLine, .whichSide])
        try await puzzles.remove(.oneLine)
        #expect(try await now()?.kinds == [.whichSide])
        try await puzzles.remove(.whichSide)
        #expect(try await now()?.kinds == [.whichSide])
    }

    @Test func theAmountIsKept() async throws {
        try await puzzles.setAmount(7)
        #expect(try await now()?.amount == 7)
        #expect(try await puzzles.openMorning(calendar.at(3, 10, 7)).left == 7)
    }

    @Test func oneKindCanHaveItsOwnAmount() async throws {
        try await start([.missingNumber, .numbersAndLetters])
        try await puzzles.setOwnAmount(.numbersAndLetters, 1)
        try await puzzles.setAmount(5)
        #expect(try await now()?.ownAmounts == [.numbersAndLetters: 1])
        for day in 1 ... 4 {
            let morning = try await puzzles.openMorning(calendar.at(3, day, 7))
            #expect(morning.left == (morning.kind == .numbersAndLetters ? 1 : 5))
            try await puzzles.solveOne()
            // One was all of them, or one of five.
            #expect(try await puzzles.openMorning(calendar.at(3, day, 7, 5)).left == (morning.left == 1 ? 0 : 5))
            try await puzzles.closeMorning()
        }
    }

    @Test func withoutItsOwnAmountItFollowsTheOthersAgain() async throws {
        try await start([.oneLine])
        try await puzzles.setOwnAmount(.oneLine, 1)
        try await puzzles.setOwnAmount(.oneLine, nil)
        #expect(try await now()?.ownAmounts == [:])
        #expect(try await puzzles.openMorning(calendar.at(3, 10, 7)).left == 3)
    }

    @Test func takenOutAndAddedAgainItHasNoAmountOfItsOwn() async throws {
        try await start([.oneLine, .whichSide])
        try await puzzles.setOwnAmount(.oneLine, 1)
        try await puzzles.remove(.oneLine)
        // The screen can be a moment behind.
        try await puzzles.setOwnAmount(.oneLine, 4)
        try await puzzles.add(.oneLine)
        #expect(try await now()?.ownAmounts == [:])
    }

    // MARK: - A morning

    /// The same kind, or "Not Now" would be a way to get an easier one.
    @Test func openedAgainItIsTheSameKindFromTheStart() async throws {
        try await start(PuzzleKind.allCases)
        let first = try await puzzles.openMorning(calendar.at(3, 10, 6))
        #expect(first.left == 3)
        try await puzzles.solveOne()
        try await puzzles.solveOne()
        #expect(try await puzzles.openMorning(calendar.at(3, 10, 6, 40)) == first)
        // Two before and one now don't add up to three.
        try await puzzles.solveOne()
        #expect(try await puzzles.openMorning(calendar.at(3, 10, 6, 50)) == first)
    }

    /// The first alarm rang to its end with one solved.
    @Test func anotherAlarmThatDayTakesAllOfThem() async throws {
        try await start([.missingNumber, .oneLine])
        _ = try await puzzles.openMorning(calendar.at(3, 10, 6))
        try await puzzles.solveOne()
        #expect(try await puzzles.openMorning(calendar.at(3, 10, 8)).left == 3)
    }

    @Test func theNextMorningIsAnotherKind() async throws {
        try await start([.missingNumber, .oneLine, .whichSide])
        var last: PuzzleKind?
        var seen: Set<PuzzleKind> = []
        for day in 1 ... 30 {
            let morning = try await puzzles.openMorning(calendar.at(3, day, 7))
            #expect(morning.kind != last)
            #expect(morning.left == 3)
            last = morning.kind
            seen.insert(morning.kind)
            try await solveAll()
        }
        #expect(seen == [.missingNumber, .oneLine, .whichSide])
    }

    /// Two alarms on one day, both solved.
    @Test func onceSolvedTheNextOneStartsOver() async throws {
        try await start([.missingNumber, .oneLine])
        let first = try await puzzles.openMorning(calendar.at(3, 10, 6))
        try await solveAll()
        let second = try await puzzles.openMorning(calendar.at(3, 10, 6, 30))
        #expect(second.kind != first.kind && second.left == 3)
    }

    @Test func oneThatWasLeftUnsolvedIsForgottenByTheNextDay() async throws {
        try await start([.missingNumber, .oneLine])
        let first = try await puzzles.openMorning(calendar.at(3, 10, 6))
        try await puzzles.solveOne()
        let next = try await puzzles.openMorning(calendar.at(3, 11, 6))
        #expect(next.kind != first.kind && next.left == 3)
    }

    @Test func withOnlyOneKindItComesEveryDay() async throws {
        try await start([.oneLine])
        for day in 1 ... 3 {
            #expect(try await puzzles.openMorning(calendar.at(3, day, 7)).kind == .oneLine)
            try await solveAll()
        }
    }

    /// Solved, but the rings are still on.
    @Test func untilItIsClosedThereIsNothingLeftToSolve() async throws {
        try await start([.missingNumber, .oneLine])
        let first = try await puzzles.openMorning(calendar.at(3, 10, 6))
        for _ in 0 ..< 4 { try await puzzles.solveOne() }
        #expect(try await puzzles.openMorning(calendar.at(3, 10, 6, 5)) == PuzzleMorning(kind: first.kind, left: 0))
        try await puzzles.closeMorning()
        #expect(try await puzzles.openMorning(calendar.at(3, 10, 6, 6)).left == 3)
    }

    /// Solving two of three and then asking for only two isn't a way to have none left.
    @Test func anotherAmountStartsOver() async throws {
        try await start([.missingNumber, .oneLine])
        _ = try await puzzles.openMorning(calendar.at(3, 10, 6))
        try await puzzles.solveOne()
        try await puzzles.solveOne()
        try await puzzles.setAmount(2)
        #expect(try await puzzles.openMorning(calendar.at(3, 10, 6, 30)).left == 2)
    }

    @Test func anotherAmountForOneKindStartsOverToo() async throws {
        try await start([.oneLine])
        _ = try await puzzles.openMorning(calendar.at(3, 10, 6))
        try await puzzles.solveOne()
        try await puzzles.solveOne()
        try await puzzles.setOwnAmount(.oneLine, 2)
        #expect(try await puzzles.openMorning(calendar.at(3, 10, 6, 30)).left == 2)
    }

    // MARK: - With VoiceOver

    @Test func withVoiceOverOnlyWhatWorksComesUp() async throws {
        try await start(PuzzleKind.allCases)
        var seen: Set<PuzzleKind> = []
        for day in 1 ... 31 {
            try await seen.insert(puzzles.openMorningWithVoiceOver(calendar.at(3, day, 7)).kind)
            try await solveAll()
        }
        #expect(seen.isDisjoint(with: [.movingDots, .oneLine]) && seen.count > 1)
    }

    @Test func turnedOnHalfwayItsAnotherKindFromTheStart() async throws {
        try await start([.movingDots, .oneLine, .whichSide])
        try await local.updateSingleton(PuzzleSettings.self) { $0.lastKind = .whichSide }
        #expect(try await puzzles.openMorning(calendar.at(3, 10, 6)).kind != .whichSide)
        try await puzzles.solveOne()
        let second = try await puzzles.openMorningWithVoiceOver(calendar.at(3, 10, 6, 5))
        #expect(second == PuzzleMorning(kind: .whichSide, left: 3))
        // It works without VoiceOver too, so turning that off again changes nothing.
        #expect(try await puzzles.openMorning(calendar.at(3, 10, 6, 10)) == second)
    }

    @Test func ifNoneOfThemWorkItIsMissingNumber() async throws {
        try await start([.oneLine])
        let first = try await puzzles.openMorningWithVoiceOver(calendar.at(3, 10, 6))
        #expect(first == PuzzleMorning(kind: .missingNumber, left: 3))
        #expect(try await puzzles.openMorningWithVoiceOver(calendar.at(3, 10, 6, 5)) == first)
        // Only for now. The list stays as it is.
        #expect(try await now()?.kinds == [.oneLine])
        #expect(try await puzzles.openMorning(calendar.at(3, 10, 6, 10)).kind == .oneLine)
    }

    /// Solved, but the rings are still on. Turning VoiceOver on doesn't take that away.
    @Test func whatIsSolvedStaysSolvedWithVoiceOver() async throws {
        try await start([.oneLine])
        _ = try await puzzles.openMorning(calendar.at(3, 10, 6))
        for _ in 0 ..< 3 { try await puzzles.solveOne() }
        #expect(try await puzzles.openMorningWithVoiceOver(calendar.at(3, 10, 6, 5)).left == 0)
    }

    // MARK: - What's saved

    /// From a newer version of the app, or a broken database.
    @Test func whatTheAppDoesntKnowIsLeftOut() async throws {
        let stack = CoreDataStack(inMemory: true)
        let context = stack.newBackgroundContext()
        try await context.perform {
            let row = NSEntityDescription.insertNewObject(forEntityName: PuzzleSettings.entityName, into: context)
            row.setValuesForKeys([
                "id": PuzzleSettings.singletonId, "kinds": ["juggling", "oneLine"], "amount": 400, "lastKind": "juggling",
                "ownAmounts": ["juggling": 3, "oneLine": 0]
            ])
            try context.save()
        }
        var stream = await PuzzleSettingsRepository.live(local: LocalDataSource(stack: stack)).settingsStream().makeAsyncIterator()
        let settings = try #require(try await stream.next())
        #expect(settings.kinds == [.oneLine] && settings.amount == 10 && settings.lastKind == nil)
        #expect(settings.ownAmounts == [.oneLine: 1])
    }
}
