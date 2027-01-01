@testable import Dysania
import Foundation
import Synchronization
import Testing

/// What's below every screen: "I'm Up", the quiz and the volume question. It's
/// 10 March in Dublin, and alarms are for 7:00 with rings from 6:50.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct RootViewModelTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 9, 22))

    private func root(
        alarms: AlarmRepository? = nil,
        hints: VolumeHintsRepository? = nil,
        puzzles: PuzzleSettingsRepository? = nil,
        service: AlarmService? = nil
    ) -> RootViewModel {
        RootViewModel(
            repository: alarms ?? app.alarms,
            hintsRepository: hints ?? app.hints,
            puzzleRepository: puzzles ?? app.puzzleSettings,
            service: service ?? app.service,
            time: app.clock.client
        )
    }

    private func saved(_ alarm: Alarm) async throws -> Alarm {
        try await app.service.saveAlarm(alarm)
        return alarm
    }

    private func hints() async throws -> VolumeHints? {
        var stream = await app.hints.hintsStream().makeAsyncIterator()
        return try await stream.next()
    }

    /// Follows the alarms until the test cancels it.
    private func follow(_ root: RootViewModel) async throws -> Task<Void, Never> {
        let task = Task { await root.followAlarms() }
        try await eventually("the alarms") { root.wakeUp(at: calendar.at(3, 10, 6, 45)) != nil }
        return task
    }

    // MARK: - "I'm Up" in the app

    @Test func imUpShowsWhileThereAreRingsToStop() async throws {
        let alarm = try await saved(.sample(turnedOnAt: app.clock.now))
        let root = root()
        let task = try await follow(root)
        defer { task.cancel() }
        #expect(root.wakeUp(at: calendar.at(3, 10, 5, 49)) == nil)
        #expect(root.wakeUp(at: calendar.at(3, 10, 5, 50))?.alarmId == alarm.id)
        #expect(root.wakeUp(at: calendar.at(3, 10, 7)) == nil)
    }

    @Test func theAlarmToBeUpByFirstComesFirst() async throws {
        let second = try await saved(.sample(upBy: .at(7, 30), turnedOnAt: app.clock.now))
        let first = try await saved(.sample(turnedOnAt: app.clock.now))
        let root = root()
        let task = try await follow(root)
        defer { task.cancel() }
        #expect(root.wakeUp(at: calendar.at(3, 10, 6, 52))?.alarmId == first.id)
        #expect(root.wakeUp(at: calendar.at(3, 10, 7))?.alarmId == second.id)
    }

    @Test func beforeTheFirstRingOneTapIsEnough() async throws {
        let alarm = try await saved(.sample(turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 30))
        let root = root()
        let wakeUp = try #require(alarm.wakeUp(at: app.clock.now, calendar: calendar))
        await root.markUp(wakeUp)
        #expect(try await app.alarms.fetch(alarm.id)?.turnedOnAt == nil)
        #expect(!root.isPresentingQuiz && root.alertError == nil)
        // It never rang, so nobody knows how loud it was.
        #expect(try await hints()?.question == .waiting)
    }

    @Test func onceItRangItTakesSolving() async throws {
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        let root = root(service: .unexpected)
        let wakeUp = try #require(alarm.wakeUp(at: calendar.at(3, 10, 6, 50), calendar: calendar))
        await root.markUp(wakeUp)
        #expect(root.isPresentingQuiz)
    }

    @Test func withThePuzzlesOffOneTapIsEnoughAfterARingToo() async throws {
        try await app.puzzleSettings.setOn(false)
        let alarm = try await saved(.sample(turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 52))
        let root = root()
        try await root.markUp(#require(alarm.wakeUp(at: app.clock.now, calendar: calendar)))
        #expect(!root.isPresentingQuiz && root.alertError == nil)
        #expect(try await !app.service.hasRingsLeft())
        #expect(try await hints()?.question == .showing)
    }

    @Test func withThePuzzlesOffRingsThatCouldntBeStoppedAreReported() async throws {
        try await app.puzzleSettings.setOn(false)
        var service = AlarmService.unexpected
        service.endWakeUps = { () async throws(AlarmServiceError) in throw .notScheduled }
        let root = root(service: service)
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        try await root.markUp(#require(alarm.wakeUp(at: calendar.at(3, 10, 6, 50), calendar: calendar)))
        #expect(!root.isPresentingQuiz)
        #expect(root.alertError?.title == "Couldn't Stop the Other Rings")
        #expect(try await hints()?.question == .waiting)
    }

    /// Nobody gets out of them because of a database that can't be read.
    @Test func puzzlesThatCantBeReadAreStillAsked() async throws {
        var puzzles = PuzzleSettingsRepository.unexpected
        puzzles.fetch = { throw Broken() }
        let root = root(puzzles: puzzles, service: .unexpected)
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        try await root.markUp(#require(alarm.wakeUp(at: calendar.at(3, 10, 6, 50), calendar: calendar)))
        #expect(root.isPresentingQuiz)
    }

    @Test func ringsThatCouldntBeStoppedAreReported() async throws {
        var service = AlarmService.unexpected
        service.markUp = { _ async throws(AlarmServiceError) in throw .notScheduled }
        let root = root(service: service)
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        try await root.markUp(#require(alarm.wakeUp(at: calendar.at(3, 10, 6, 30), calendar: calendar)))
        #expect(root.alertError?.title == "Couldn't Stop the Other Rings")
        #expect(root.alertError?.message.contains(alarm.upBy.text) == true)
    }

    // MARK: - "I'm Up" on the alarm itself

    /// One ring was answered. The stream ends after it, so following it returns.
    private var answered: AlarmService {
        var service = app.service
        service.ringAnswers = { AsyncStream { $0.yield(); $0.finish() } }
        return service
    }

    @Test func theQuizOpensByItself() async throws {
        let alarm = try await saved(.sample(turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 50))
        // Nothing was loaded yet, like when the ring opens the app.
        let root = root(service: answered)
        await root.followRingAnswers()
        #expect(root.isPresentingQuiz)
        #expect(try await hints()?.question == .waiting)
    }

    @Test func withThePuzzlesOffImUpOnTheAlarmEndsIt() async throws {
        try await app.puzzleSettings.setOn(false)
        _ = try await saved(.sample(turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 50))
        let root = root(service: answered)
        await root.followRingAnswers()
        #expect(!root.isPresentingQuiz)
        #expect(try await !app.service.hasRingsLeft())
        #expect(try await hints()?.question == .showing)
    }

    @Test func afterTheLastRingThereIsOnlyTheQuestion() async throws {
        _ = try await saved(.sample(turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 7))
        let root = root(service: answered)
        await root.followRingAnswers()
        #expect(!root.isPresentingQuiz)
        #expect(try await hints()?.question == .showing)
    }

    /// Up by 7:30 rang at 6:30 and rings again at 7:00. Up by 7:00 hasn't started, but
    /// its first ring is sooner.
    @Test func itsForAnAlarmThatRangAndNotTheNextOne() async throws {
        _ = try await saved(.sample(upBy: .at(7, 30), rings: [60, 30, 0], turnedOnAt: app.clock.now))
        _ = try await saved(.sample(turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 31))
        let root = root(service: answered)
        await root.followRingAnswers()
        #expect(root.isPresentingQuiz)
        #expect(try await hints()?.question == .waiting)
    }

    /// Another alarm rang while the quiz was open. Solving it ends that one too.
    @Test func aQuizBeingSolvedDoesntStartOver() async throws {
        let alarm = try await saved(.sample(turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 56))
        let root = root(service: answered)
        try await root.markUp(#require(alarm.wakeUp(at: app.clock.now, calendar: calendar)))
        let number = root.quizNumber
        await root.followRingAnswers()
        #expect(root.isPresentingQuiz && root.quizNumber == number)
    }

    /// It was left open, saying that the rings are off.
    @Test func aQuizThatIsOverMakesRoomForTheNext() async throws {
        let root = try await rootWithOpenQuiz()
        root.quizEnded()
        let number = root.quizNumber
        app.clock.move(to: calendar.at(3, 10, 6, 55))
        await root.followRingAnswers()
        #expect(root.isPresentingQuiz && root.quizNumber == number + 1)
    }

    /// Solved in part and never closed. Today's starts from the beginning.
    @Test func yesterdaysQuizStartsOver() async throws {
        let root = try await rootWithOpenQuiz()
        let number = root.quizNumber
        app.clock.move(to: calendar.at(3, 11, 6, 50))
        await root.followRingAnswers()
        #expect(root.isPresentingQuiz && root.quizNumber == number + 1)
    }

    /// Both happen at once when a ring opens the app. It mustn't go on with the old screen.
    @Test func yesterdaysQuizStartsOverAlsoWhenTheAppOpensFirst() async throws {
        let root = try await rootWithOpenQuiz()
        root.quizEnded()
        let number = root.quizNumber
        app.clock.move(to: calendar.at(3, 11, 6, 50))
        await root.appBecameActive()
        await root.followRingAnswers()
        #expect(root.isPresentingQuiz && root.quizNumber > number)
        // The question from yesterday is still there after today's quiz.
        await root.appWentToBackground()
        #expect(try await hints()?.question == .showing)
    }

    /// Also when the screen locks. Someone may have gone back to sleep.
    @Test func leavingTheAppClosesTheQuiz() async throws {
        let root = try await rootWithOpenQuiz()
        let number = root.quizNumber
        await root.appWentToBackground()
        #expect(!root.isPresentingQuiz)
        #expect(try await hints()?.question == .waiting)
        app.clock.move(to: calendar.at(3, 10, 6, 55))
        await root.appBecameActive()
        await root.followRingAnswers()
        #expect(root.isPresentingQuiz && root.quizNumber == number + 1)
    }

    /// There's nothing left to solve, and it says when the next ring is.
    @Test func leavingTheAppKeepsAQuizThatIsOver() async throws {
        let root = try await rootWithOpenQuiz()
        root.quizEnded()
        await root.appWentToBackground()
        #expect(root.isPresentingQuiz)
    }

    @Test func openingTheAppClosesYesterdaysQuiz() async throws {
        let root = try await rootWithOpenQuiz()
        app.clock.move(to: calendar.at(3, 10, 6, 58))
        await root.appBecameActive()
        #expect(root.isPresentingQuiz)
        app.clock.move(to: calendar.at(3, 11, 6, 52))
        await root.appBecameActive()
        #expect(!root.isPresentingQuiz)
    }

    /// The quiz covers the question, so it would be gone without anyone having seen it.
    @Test func theVolumeQuestionWaitsForTheQuizToClose() async throws {
        let root = try await rootWithOpenQuiz()
        root.quizEnded()
        #expect(try await hints()?.question == .waiting)
        await root.closeQuiz()
        #expect(!root.isPresentingQuiz)
        #expect(try await hints()?.question == .showing)
    }

    @Test func notNowAsksNothing() async throws {
        let root = try await rootWithOpenQuiz()
        await root.closeQuiz()
        #expect(!root.isPresentingQuiz)
        #expect(try await hints()?.question == .waiting)
    }

    /// What's open below would come back after the quiz.
    @Test func theQuizClosesWhatIsOpen() async throws {
        let alarm = try await saved(.sample(turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 52))
        let root = root()
        root.isPresentingVolumeHelp = true
        root.alertError = .puzzlesAreLocked
        try await root.markUp(#require(alarm.wakeUp(at: app.clock.now, calendar: calendar)))
        #expect(root.isPresentingQuiz && !root.isPresentingVolumeHelp && root.alertError == nil)
    }

    /// For an alarm that rings every day at 6:50. It's 6:52 on 10 March.
    private func rootWithOpenQuiz() async throws -> RootViewModel {
        let alarm = try await saved(.sample(weekdays: .everyDay, turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 52))
        let root = root(service: answered)
        try await root.markUp(#require(alarm.wakeUp(at: app.clock.now, calendar: calendar)))
        #expect(root.isPresentingQuiz)
        return root
    }

    @Test func anAnswerWithUnreadableAlarmsDoesNothing() async {
        var alarms = AlarmRepository.unexpected
        alarms.fetchAll = { throw Broken() }
        let root = root(alarms: alarms, hints: .unexpected, service: answered)
        await root.followRingAnswers()
        #expect(!root.isPresentingQuiz && root.alertError == nil)
    }

    @Test func unreadableAlarmsAreLeftToTheList() async {
        var alarms = AlarmRepository.unexpected
        alarms.alarmsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        let root = root(alarms: alarms)
        await root.followAlarms()
        #expect(root.alertError == nil)
        #expect(root.wakeUp(at: calendar.at(3, 10, 6, 55)) == nil)
    }

    // MARK: - The volume question

    @Test func theQuestionShowsUntilItsAnswered() async throws {
        let root = root()
        let task = Task { await root.followVolumeHints() }
        defer { task.cancel() }
        await root.askAboutVolume()
        try await eventually("the question") { root.isAskingAboutVolume }
        await root.answerLoudEnough()
        try await eventually("the question to go") { !root.isAskingAboutVolume }
        #expect(!root.isPresentingVolumeHelp && root.alertError == nil)
        await root.askAboutVolume()
        #expect(try await hints()?.question == .done)
    }

    @Test func tooQuietOpensTheSteps() async throws {
        let root = root()
        await root.askAboutVolume()
        await root.answerTooQuiet()
        #expect(root.isPresentingVolumeHelp)
        #expect(try await hints()?.question == .done)
    }

    @Test func ignoringItIsAnAnswerToo() async throws {
        let root = root()
        await root.askAboutVolume()
        await root.appWentToBackground()
        #expect(try await hints()?.question == .done)
    }

    @Test func onlyAnAnswerThatIsLostIsReported() async {
        var broken = VolumeHintsRepository.unexpected
        broken.ask = { throw Broken() }
        broken.closeQuestion = { throw Broken() }
        broken.closeAll = { throw Broken() }
        broken.hintsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        let root = root(hints: broken)
        await root.followVolumeHints()
        await root.askAboutVolume()
        await root.appWentToBackground()
        await root.answerTooQuiet()
        #expect(root.alertError == nil && !root.isAskingAboutVolume)
        // The steps still open.
        #expect(root.isPresentingVolumeHelp)
        await root.answerLoudEnough()
        #expect(root.alertError?.title == "Couldn't Save Your Answer")
    }

    // MARK: - Opening the app

    @Test func openingTheAppBringsBackWhatWasQuiet() async throws {
        let alarm = Alarm.sample(
            weekdays: [.wednesday], turnedOnAt: calendar.at(3, 1, 12), quietUntil: calendar.at(3, 10, 7)
        )
        app.clock.move(to: calendar.at(3, 10, 6))
        _ = try await saved(alarm)
        #expect(app.ios.schedules.contains(.on(calendar.at(3, 17, 7))))
        app.clock.move(to: calendar.at(3, 10, 9))
        let root = root()
        await root.appBecameActive()
        #expect(app.ios.schedules.contains(.weekly(.at(7), [.wednesday])))
        #expect(root.alertError == nil)
    }

    @Test(arguments: [
        (.tooManyRings, "Some Rings Won't Go Off"), (.notScheduled, "Couldn't Check Your Alarms")
    ] as [(AlarmServiceError, String)])
    func openingTheAppSaysWhatWentWrong(error: AlarmServiceError, title: String) async {
        var service = AlarmService.unexpected
        service.sync = { () async throws(AlarmServiceError) in throw error }
        let root = root(service: service)
        await root.appBecameActive()
        #expect(root.alertError?.title == title)
    }

    // MARK: - Configs that changed somewhere else

    private let standard = RingPlan.severity(.standard)

    /// Two alarms that still have older rings of Standard.
    private func saveAlarmsBehind() async throws {
        try await app.alarms.save(.sample(upBy: .at(8), plan: standard, rings: [30, 20, 10, 0], turnedOnAt: nil))
        try await app.alarms.save(.sample(upBy: .at(9), plan: standard, rings: [30, 20, 10, 0], turnedOnAt: nil))
    }

    @Test func openingTheAppAsksAboutRingsThatChanged() async throws {
        let root = root()
        await root.appBecameActive()
        #expect(root.ringUpdate == nil)
        try await saveAlarmsBehind()
        await root.appBecameActive()
        #expect(root.ringUpdate?.title == "Standard Has Changed")
        #expect(root.ringUpdate?.updateTitle == "Update 2 Alarms")
    }

    @Test func updatingGivesTheAlarmsTheNewRings() async throws {
        try await saveAlarmsBehind()
        let root = root()
        await root.appBecameActive()
        try await root.takeRingUpdate(#require(root.ringUpdate))
        #expect(try await app.alarms.fetchAll().map(\.rings) == [Severity.standard.rings, Severity.standard.rings])
        #expect(root.ringUpdate == nil && root.alertError == nil)
    }

    @Test func keepingMakesTheAlarmsCustom() async throws {
        try await saveAlarmsBehind()
        let root = root()
        await root.appBecameActive()
        try await root.keepFormerRings(#require(root.ringUpdate))
        #expect(try await app.alarms.fetchAll().map(\.plan) == [.custom, .custom])
        #expect(try await app.alarms.fetchAll().map(\.rings) == [[30, 20, 10, 0], [30, 20, 10, 0]])
        #expect(root.ringUpdate == nil && root.alertError == nil)
        // It's settled, so it isn't asked again.
        await root.appBecameActive()
        #expect(root.ringUpdate == nil)
    }

    @Test func theNextOneIsAskedAfterTheAnswer() async throws {
        try await saveAlarmsBehind()
        try await app.alarms.save(.sample(upBy: .at(10), plan: .severity(.severe), rings: [60, 0], turnedOnAt: nil))
        let root = root()
        await root.appBecameActive()
        try await root.keepFormerRings(#require(root.ringUpdate))
        #expect(root.ringUpdate?.title == "Severe Has Changed")
        #expect(root.ringUpdate?.updateTitle == "Update the Alarm")
    }

    @Test(arguments: [
        (.notSaved, "Couldn't Change the Alarms Using Standard"), (.active, "Can't Change Standard Yet"),
        (.tooManyRings, "Some Rings Won't Go Off"), (.notScheduled, "Couldn't Check Your Alarms")
    ] as [(AlarmServiceError, String)])
    func anAnswerThatFailsSaysWhatWentWrong(error: AlarmServiceError, title: String) async throws {
        try await saveAlarmsBehind()
        var service = app.service
        service.takeRingUpdate = { _ async throws(AlarmServiceError) in throw error }
        service.keepFormerRings = { _ async throws(AlarmServiceError) in throw error }
        let root = root(service: service)
        await root.appBecameActive()
        let update = try #require(root.ringUpdate)
        await root.takeRingUpdate(update)
        #expect(root.alertError?.title == title && root.ringUpdate == nil)
        root.alertError = nil
        await root.keepFormerRings(update)
        #expect(root.alertError?.title == title)
    }

    @Test func ringsThatCantBeLookedUpArentAskedAbout() async {
        var service = app.service
        service.ringUpdates = { throw Broken() }
        let root = root(service: service)
        await root.appBecameActive()
        #expect(root.ringUpdate == nil && root.alertError == nil)
    }
}
