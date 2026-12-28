@testable import Dysania
import Foundation
import Synchronization
import Testing

/// What's below every screen: "I'm Up", the problems and the volume question. It's
/// 10 March in Dublin, and alarms are for 7:00 with rings from 6:50.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct RootViewModelTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 9, 22))

    private func root(
        alarms: AlarmRepository? = nil,
        hints: VolumeHintsRepository? = nil,
        service: AlarmService? = nil
    ) -> RootViewModel {
        RootViewModel(
            repository: alarms ?? app.alarms,
            hintsRepository: hints ?? app.hints,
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
        #expect(!root.isPresentingProblems && root.alertError == nil)
        // It never rang, so nobody knows how loud it was.
        #expect(try await hints()?.question == .waiting)
    }

    @Test func onceItRangItTakesSolving() async throws {
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        let root = root(service: .unexpected)
        let wakeUp = try #require(alarm.wakeUp(at: calendar.at(3, 10, 6, 50), calendar: calendar))
        await root.markUp(wakeUp)
        #expect(root.isPresentingProblems)
        #expect(root.problemsAlarmId == alarm.id)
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

    @Test func theProblemsOpenByThemselves() async throws {
        let alarm = try await saved(.sample(turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 50))
        // Nothing was loaded yet, like when the ring opens the app.
        let root = root(service: answered)
        await root.followRingAnswers()
        #expect(root.isPresentingProblems)
        #expect(root.problemsAlarmId == alarm.id)
        #expect(try await hints()?.question == .waiting)
    }

    @Test func afterTheLastRingThereIsOnlyTheQuestion() async throws {
        _ = try await saved(.sample(turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 7))
        let root = root(service: answered)
        await root.followRingAnswers()
        #expect(!root.isPresentingProblems)
        #expect(try await hints()?.question == .showing)
    }

    /// Up by 7:30 rang at 6:30 and rings again at 7:00. Up by 7:00 hasn't started, but
    /// its first ring is sooner.
    @Test func itsForAnAlarmThatRangAndNotTheNextOne() async throws {
        let rang = try await saved(.sample(upBy: .at(7, 30), rings: [60, 30, 0], turnedOnAt: app.clock.now))
        _ = try await saved(.sample(turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 31))
        let root = root(service: answered)
        await root.followRingAnswers()
        #expect(root.isPresentingProblems)
        #expect(root.problemsAlarmId == rang.id)
        #expect(try await hints()?.question == .waiting)
    }

    @Test func problemsBeingSolvedDontStartOver() async throws {
        _ = try await saved(.sample(turnedOnAt: app.clock.now))
        let solving = Alarm.sample(upBy: .at(7, 5), turnedOnAt: app.clock.now)
        app.clock.move(to: calendar.at(3, 10, 6, 56))
        let root = root(service: answered)
        try await root.markUp(#require(solving.wakeUp(at: app.clock.now, calendar: calendar)))
        await root.followRingAnswers()
        #expect(root.problemsAlarmId == solving.id)
    }

    @Test func anAnswerWithUnreadableAlarmsDoesNothing() async {
        var alarms = AlarmRepository.unexpected
        alarms.fetchAll = { throw Broken() }
        let root = root(alarms: alarms, hints: .unexpected, service: answered)
        await root.followRingAnswers()
        #expect(!root.isPresentingProblems && root.alertError == nil)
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

    @Test func theRouterGoesToTheConfigs() {
        let root = root()
        root.router.navigate(to: .configs)
        #expect(root.router.path == [.configs])
    }
}
