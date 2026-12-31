@testable import Dysania
import Foundation
import Synchronization
import Testing

/// Solving what it takes to end the alarms that have started. It's 6:52 on 10 March in
/// Dublin. The alarm is for 7:00 and rang at 6:50.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct QuizViewModelTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 9, 22))
    private let voiceOver = FakeVoiceOver()

    private func quiz(
        amount: Int = 2,
        weekdays: Set<Weekday> = [],
        settings: PuzzleSettingsRepository? = nil,
        service: AlarmService? = nil
    ) async throws -> QuizViewModel {
        try await app.puzzleSettings.setAmount(amount)
        try await app.service.saveAlarm(.sample(weekdays: weekdays, turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 52))
        return await opened(settings: settings, service: service)
    }

    private func opened(settings: PuzzleSettingsRepository? = nil, service: AlarmService? = nil) async -> QuizViewModel {
        let quiz = QuizViewModel(
            repository: settings ?? app.puzzleSettings,
            alarmRepository: app.alarms,
            service: service ?? app.service,
            voiceOver: voiceOver.client,
            time: app.clock.client,
            pause: { _ in }
        )
        await quiz.setup()
        return quiz
    }

    private func solve(_ quiz: QuizViewModel) async throws {
        let round = try #require(quiz.round)
        await round.solve(round.number)
    }

    // MARK: - Solving

    @Test func theLastOneStopsTheRingsAndNoneBefore() async throws {
        let quiz = try await quiz(amount: 3)
        for left in [3, 2, 1] {
            #expect(quiz.left == left && quiz.step == .solving)
            #expect(!app.ios.rings.isEmpty)
            try await solve(quiz)
        }
        #expect(quiz.step == .done(nextRing: nil))
        #expect(app.ios.rings.isEmpty)
        #expect(quiz.alertError == nil)
    }

    /// A number of right answers in total is enough.
    @Test func aMistakeNeitherCountsNorCosts() async throws {
        let quiz = try await quiz()
        try await #require(quiz.round).miss(1, "It was 7, not 8.", typed: 8)
        #expect(quiz.round?.isWrong == true && quiz.left == 2)
        quiz.round?.next()
        try await solve(quiz)
        #expect(quiz.left == 1)
        try await #require(quiz.round).miss(3, "It was 7, not 8.", typed: 8)
        #expect(quiz.round?.isWrong == true && quiz.left == 1)
    }

    /// One, then more sleep, then another one isn't being awake.
    @Test func comingBackStartsOver() async throws {
        let first = try await quiz(amount: 3)
        try await solve(first)
        let second = await opened()
        #expect(second.left == 3)
        guard case .loaded = second.viewState else { Issue.record("It didn't open"); return }
    }

    @Test func aSolvedOneThatCantBeSavedStillCounts() async throws {
        var broken = app.puzzleSettings
        broken.solveOne = { throw Broken() }
        let quiz = try await quiz(amount: 1, settings: broken)
        try await solve(quiz)
        #expect(quiz.step == .done(nextRing: nil) && quiz.alertError == nil)
    }

    // MARK: - With VoiceOver

    private func onlyMovingDots() async throws {
        try await app.puzzles.remove(.missingNumber)
        try await app.puzzles.remove(.rememberNumbers)
    }

    private func isMovingDots(_ quiz: QuizViewModel) -> Bool {
        if case .movingDots = quiz.round?.puzzle { true } else { false }
    }

    private func isMissingNumber(_ quiz: QuizViewModel) -> Bool {
        if case .missingNumber = quiz.round?.puzzle { true } else { false }
    }

    @Test func withVoiceOverThereIsAlwaysOneToSolve() async throws {
        try await onlyMovingDots()
        voiceOver.turn(on: true)
        let quiz = try await quiz()
        #expect(isMissingNumber(quiz) && quiz.left == 2)
        try await solve(quiz)
        try await solve(quiz)
        #expect(quiz.step == .done(nextRing: nil) && app.ios.rings.isEmpty)
    }

    @Test func turnedOnLaterItMakesRoomForOneThatWorks() async throws {
        try await onlyMovingDots()
        let quiz = try await quiz()
        #expect(isMovingDots(quiz))
        try await solve(quiz)
        voiceOver.turn(on: true)
        try await eventually("the other puzzle") { isMissingNumber(quiz) }
        #expect(quiz.left == 2 && quiz.step == .solving)
    }

    /// Nothing is lost when it could be solved all along.
    @Test func turnedOnLaterAPuzzleThatWorksStays() async throws {
        try await app.puzzles.remove(.movingDots)
        let quiz = try await quiz()
        try await solve(quiz)
        let round = quiz.round
        voiceOver.turn(on: true)
        voiceOver.turn(on: false)
        for _ in 0 ..< 20 { await Task.yield() }
        #expect(quiz.round === round && quiz.left == 1)
    }

    @Test func itStopsFollowingVoiceOverWhenItsGone() async throws {
        var quiz: QuizViewModel? = try await quiz()
        weak let gone = quiz
        quiz = nil
        try await eventually("the quiz to go") { gone == nil }
    }

    // MARK: - What it says

    @Test func theRingsLeftGoDownWithTheTime() async throws {
        let quiz = try await quiz()
        #expect(quiz.ringsLeftText(at: calendar.at(3, 10, 6, 52)) == "2 rings left")
        #expect(quiz.ringsLeftText(at: calendar.at(3, 10, 6, 55)) == "1 ring left")
        #expect(quiz.ringsLeftText(at: calendar.at(3, 10, 7)) == nil)
    }

    @Test func itSaysWhenTheNextRingIs() async throws {
        let quiz = try await quiz(amount: 1, weekdays: .everyDay)
        try await solve(quiz)
        #expect(quiz.step == .done(nextRing: calendar.at(3, 11, 6, 50)))
        #expect(quiz.nextRingText(nil) == "No other alarm is on.")
        #expect(quiz.nextRingText(calendar.at(3, 10, 9, 20)) == "The next ring is at \(ClockTime.at(9, 20).text).")
        #expect(quiz.nextRingText(calendar.at(3, 11, 6)) == "The next ring is tomorrow at \(ClockTime.at(6).text).")
        #expect(quiz.nextRingText(calendar.at(3, 12, 6)) == "The next ring is on Friday at \(ClockTime.at(6).text).")
    }

    // MARK: - When something fails

    @Test func puzzlesThatCantBeReadAreReported() async throws {
        var broken = PuzzleSettingsRepository.unexpected
        broken.openMorning = { _ in throw Broken() }
        let quiz = await opened(settings: broken, service: .unexpected)
        guard case let .error(error) = quiz.viewState else { Issue.record("It opened"); return }
        #expect(error.title == "Couldn't Open the Puzzles")
    }

    @Test func nothingHasToBeSolvedAgain() async throws {
        var ios = app.ios.client
        ios.cancel = { _ in throw Broken() }
        let quiz = try await quiz(amount: 1, service: app.service(alarmKit: ios))
        try await solve(quiz)
        #expect(quiz.step == .stillRinging)
        #expect(quiz.alertError?.title == "Couldn't Stop the Other Rings")
        await quiz.stopRings()
        #expect(quiz.step == .stillRinging)
    }

    /// "Not Now" with the rings still on, then "I'm Up" again.
    @Test func comingBackDoesntMeanSolvingAgain() async throws {
        var service = AlarmService.unexpected
        service.endWakeUps = { () async throws(AlarmServiceError) in throw .notSaved }
        let first = try await quiz(service: service)
        try await solve(first)
        try await solve(first)
        #expect(first.step == .stillRinging)
        let second = await opened()
        #expect(second.step == .stillRinging && second.alertError == nil)
        await second.stopRings()
        #expect(second.step == .done(nextRing: nil) && app.ios.rings.isEmpty)
        // Over, so the next alarm starts from the beginning.
        #expect(try await app.puzzleSettings.openMorning(app.clock.now).left == 2)
    }

    @Test func tryingAgainStopsThem() async throws {
        let isBroken = Mutex(true)
        let next = calendar.at(3, 11, 6)
        var service = AlarmService.unexpected
        service.endWakeUps = { () async throws(AlarmServiceError) in
            if isBroken.withLock({ $0 }) { throw .notScheduled }
            return next
        }
        let quiz = try await quiz(amount: 1, service: service)
        try await solve(quiz)
        #expect(quiz.step == .stillRinging)
        isBroken.withLock { $0 = false }
        await quiz.stopRings()
        #expect(quiz.step == .done(nextRing: next))
    }
}
