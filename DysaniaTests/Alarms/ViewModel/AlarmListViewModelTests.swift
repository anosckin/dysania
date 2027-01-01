@testable import Dysania
import Foundation
import Synchronization
import Testing

/// It's 5:00 on Wednesday 10 March in Dublin. Alarms are for 7:00 with rings from 6:50.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct AlarmListViewModelTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 10, 5))

    private func list(
        alarms: AlarmRepository? = nil,
        configs: RingConfigRepository? = nil,
        hints: VolumeHintsRepository? = nil,
        service: AlarmService? = nil
    ) -> AlarmListViewModel {
        AlarmListViewModel(
            repository: alarms ?? app.alarms,
            configRepository: configs ?? app.configs,
            hintsRepository: hints ?? app.hints,
            service: service ?? app.service,
            time: app.clock.client
        )
    }

    private func saved(_ alarm: Alarm) async throws -> Alarm {
        try await app.service.saveAlarm(alarm)
        return alarm
    }

    private func tip() async throws -> VolumeHints.Progress? {
        var stream = await app.hints.hintsStream().makeAsyncIterator()
        return try await stream.next()?.tip
    }

    // MARK: - Loading

    @Test func itLoadsTheAlarmsInOrder() async throws {
        let late = try await saved(.sample(upBy: .at(9), turnedOnAt: app.clock.now))
        let early = try await saved(.sample(turnedOnAt: nil))
        let list = list()
        guard case .idle = list.viewState else { Issue.record("It started by itself"); return }
        await list.setup()
        guard case .loaded = list.viewState else { Issue.record("It didn't load"); return }
        #expect(list.alarms == [early, late])
        #expect(!list.isPresentingEditor && !list.isPresentingVolumeHelp)
    }

    @Test func itLoadsOnlyOnce() async throws {
        let reads = Mutex(0)
        var alarms = app.alarms
        alarms.fetchAll = { reads.withLock { $0 += 1 }; return [] }
        let list = list(alarms: alarms)
        await list.setup()
        await list.setup()
        #expect(reads.withLock { $0 } == 1)
    }

    @Test func aListThatCantBeReadSaysSo() async {
        var alarms = AlarmRepository.unexpected
        alarms.fetchAll = { throw Broken() }
        var configs = RingConfigRepository.unexpected
        configs.fetchAll = { throw Broken() }
        for list in [list(alarms: alarms), list(configs: configs)] {
            await list.setup()
            #expect(error(of: list)?.title == "Couldn't Load Your Alarms")
        }
    }

    private func error(of list: AlarmListViewModel) -> UserFacingError? {
        if case let .error(error) = list.viewState { error } else { nil }
    }

    // MARK: - Following changes

    @Test func itFollowsTheAlarms() async throws {
        let list = list()
        await list.setup()
        #expect(list.alarms.isEmpty)
        let alarm = try await saved(.sample(turnedOnAt: app.clock.now))
        try await eventually("the new alarm") { list.alarms == [alarm] }
        try await app.service.delete(alarm.id)
        try await eventually("the alarm to go") { list.alarms.isEmpty }
    }

    @Test func itFollowsTheNamesOfConfigs() async throws {
        var config = RingConfig(id: UUID(), name: "No Excuses", rings: [10, 5, 0])
        try await app.configService.save(config)
        let alarm = Alarm.sample(plan: .config(id: config.id), turnedOnAt: nil)
        let list = list()
        await list.setup()
        #expect(list.planName(of: alarm) == "No Excuses")
        config.name = "Soft Start"
        try await app.configService.save(config)
        try await eventually("the new name") { list.planName(of: alarm) == "Soft Start" }
    }

    @Test func aStreamThatBreaksSaysSo() async throws {
        var alarms = app.alarms
        alarms.alarmsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        var configs = app.configs
        configs.configsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        for list in [list(alarms: alarms), list(configs: configs)] {
            await list.setup()
            try await eventually("the error") { error(of: list)?.title == "Couldn't Load Your Alarms" }
        }
    }

    @Test func itStopsFollowingWhenItsGone() async throws {
        let ended = Mutex(0)
        var alarms = app.alarms
        alarms.alarmsStream = { AsyncThrowingStream { $0.onTermination = { _ in ended.withLock { $0 += 1 } } } }
        var configs = app.configs
        configs.configsStream = { AsyncThrowingStream { $0.onTermination = { _ in ended.withLock { $0 += 1 } } } }
        var hints = app.hints
        hints.hintsStream = { AsyncThrowingStream { $0.onTermination = { _ in ended.withLock { $0 += 1 } } } }
        var list: AlarmListViewModel? = list(alarms: alarms, configs: configs, hints: hints)
        await list?.setup()
        weak let gone = list
        list = nil
        try await eventually("the list to go") { gone == nil }
        try await eventually("all three streams to end") { ended.withLock { $0 } == 3 }
    }

    @Test func everyPlanHasAName() async {
        let list = list()
        await list.setup()
        for severity in Severity.allCases {
            #expect(list.planName(of: .sample(plan: .severity(severity), turnedOnAt: nil)) == severity.name)
        }
        #expect(list.planName(of: .sample(plan: .custom, turnedOnAt: nil)) == "Custom")
        // Gone in between.
        #expect(list.planName(of: .sample(plan: .config(id: UUID()), turnedOnAt: nil)) == "Custom")
    }

    // MARK: - Not allowed to ring

    @Test func itWarnsWhenAnAlarmThatIsOnCantRing() async throws {
        let alarm = try await saved(.sample(turnedOnAt: app.clock.now))
        app.ios.setAllowed(false)
        let list = list()
        await list.setup()
        #expect(list.isBlocked(at: app.clock.now))
        // It's over by then.
        #expect(!list.isBlocked(at: calendar.at(3, 10, 7)))
        try await app.service.turnOff(alarm.id)
        try await eventually("the alarm to be off") { !list.isBlocked(at: app.clock.now) }
    }

    @Test func theWarningGoesOnceItsAllowed() async throws {
        _ = try await saved(.sample(turnedOnAt: app.clock.now))
        app.ios.setAllowed(false)
        let list = list()
        await list.setup()
        app.ios.setAllowed(true)
        #expect(list.isBlocked(at: app.clock.now))
        await list.refresh()
        #expect(!list.isBlocked(at: app.clock.now))
    }

    // MARK: - Opening the editor

    @Test func theEditorOpensForANewAlarmOrThatOne() {
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        let list = list()
        list.presentEdit(alarm)
        #expect(list.isPresentingEditor)
        #expect(list.editingAlarmId == alarm.id)
        list.isPresentingEditor = false
        list.presentNewAlarm()
        #expect(list.isPresentingEditor)
        #expect(list.editingAlarmId == nil)
    }

    @Test func aRingingAlarmCantBeEdited() {
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        let list = list()
        app.clock.move(to: calendar.at(3, 10, 6, 50))
        list.presentEdit(alarm)
        #expect(!list.isPresentingEditor)
        #expect(list.alertError == .alarmIsActive(alarm))
        #expect(list.alertError?.title.contains(alarm.upBy.text) == true)
    }

    @Test func anAlarmWithANameIsCalledByIt() {
        let alarm = Alarm.sample(name: "Gym", turnedOnAt: app.clock.now)
        let list = list()
        app.clock.move(to: calendar.at(3, 10, 6, 50))
        list.presentEdit(alarm)
        #expect(list.alertError?.title == "Can't Change Gym Yet")
    }

    // MARK: - On, off and delete

    @Test func theSwitchTurnsItOffAndOn() async throws {
        let alarm = try await saved(.sample(turnedOnAt: app.clock.now))
        let list = list()
        await list.setOn(false, alarm)
        #expect(try await app.alarms.fetch(alarm.id)?.turnedOnAt == nil)
        #expect(app.ios.rings.isEmpty)
        app.clock.move(to: calendar.at(3, 10, 5, 30))
        await list.setOn(true, alarm)
        #expect(try await app.alarms.fetch(alarm.id)?.turnedOnAt == app.clock.now)
        #expect(app.ios.rings.count == 3)
        #expect(list.alertError == nil && list.permissionError == nil)
    }

    @Test func deletingTakesItAway() async throws {
        let alarm = try await saved(.sample(turnedOnAt: app.clock.now))
        let list = list()
        await list.delete(alarm)
        #expect(try await app.alarms.fetchAll().isEmpty)
        #expect(list.alertError == nil)
    }

    @Test func turningOnNeedsPermission() async {
        let alarm = Alarm.sample(turnedOnAt: nil)
        // Nothing else is called, so it stays off.
        var service = AlarmService.unexpected
        service.isAllowed = { false }
        service.requestPermission = { false }
        let denied = list(service: service)
        await denied.setOn(true, alarm)
        #expect(denied.permissionError == .alarmsNotAllowed)

        service.requestPermission = { throw Broken() }
        let failed = list(service: service)
        await failed.setOn(true, alarm)
        #expect(failed.permissionError == .couldNotAskForAlarms)
        #expect(failed.alertError == nil)
    }

    @Test func turningOffAndDeletingDontAskForPermission() async {
        var service = AlarmService.unexpected
        service.turnOff = { _ in }
        service.delete = { _ in }
        let list = list(service: service)
        await list.setOn(false, .sample(turnedOnAt: app.clock.now))
        await list.delete(.sample(turnedOnAt: app.clock.now))
        #expect(list.permissionError == nil && list.alertError == nil)
    }

    // MARK: - What went wrong

    @Test(arguments: [
        (.notSaved, "Couldn't Turn On"), (.active, "Can't Change"), (.tooManyRings, "No Room"), (.notScheduled, "May Not Ring")
    ] as [(AlarmServiceError, String)])
    func turningOnSaysWhatWentWrong(error: AlarmServiceError, title: String) async throws {
        var service = AlarmService.unexpected
        service.isAllowed = { true }
        service.requestPermission = { true }
        service.turnOn = { _ async throws(AlarmServiceError) in throw error }
        try await expectError(title, service) { await $0.setOn(true, $1) }
    }

    @Test(arguments: [
        (.notSaved, "Couldn't Turn Off"), (.active, "Can't Change"), (.tooManyRings, "May Still Ring"), (.notScheduled, "May Still Ring")
    ] as [(AlarmServiceError, String)])
    func turningOffSaysWhatWentWrong(error: AlarmServiceError, title: String) async throws {
        var service = AlarmService.unexpected
        service.turnOff = { _ async throws(AlarmServiceError) in throw error }
        try await expectError(title, service) { await $0.setOn(false, $1) }
    }

    @Test(arguments: [
        (.notSaved, "Couldn't Delete"), (.active, "Can't Change"), (.tooManyRings, "May Still Ring"), (.notScheduled, "May Still Ring")
    ] as [(AlarmServiceError, String)])
    func deletingSaysWhatWentWrong(error: AlarmServiceError, title: String) async throws {
        var service = AlarmService.unexpected
        service.delete = { _ async throws(AlarmServiceError) in throw error }
        try await expectError(title, service) { await $0.delete($1) }
    }

    /// Every title also names the alarm.
    private func expectError(
        _ title: String,
        _ service: AlarmService,
        action: (AlarmListViewModel, Alarm) async -> Void
    ) async throws {
        let alarm = Alarm.sample(upBy: .at(7, 45), turnedOnAt: app.clock.now)
        let list = list(service: service)
        await action(list, alarm)
        let error = try #require(list.alertError)
        #expect(error.title.contains(title))
        #expect(error.title.contains(alarm.upBy.text))
        #expect(!error.message.isEmpty)
    }

    // MARK: - Skipping once

    @Test func skippingAsksFirstAndThenKeepsThatDayQuiet() async throws {
        let alarm = try await saved(.sample(name: "Work", weekdays: .everyDay, turnedOnAt: app.clock.now))
        let list = list()
        list.askToSkip(alarm)
        let question = try #require(list.skipQuestion)
        #expect(question.day == "Wednesday")
        #expect(question.explanation == "Work won't ring on Wednesday. It rings again on Thursday.")
        #expect(try await app.alarms.fetch(alarm.id)?.quietUntil == nil)

        await list.skip(question)
        #expect(try await app.alarms.fetch(alarm.id)?.quietUntil == calendar.at(3, 10, 7))
        #expect(list.alertError == nil)

        let skipped = try #require(try await app.alarms.fetch(alarm.id))
        await list.unskip(skipped)
        #expect(try await app.alarms.fetch(alarm.id)?.quietUntil == nil)
        #expect(list.alertError == nil)
    }

    @Test func anAlarmThatStartedRingingIsntAskedAbout() {
        let alarm = Alarm.sample(weekdays: .everyDay, turnedOnAt: app.clock.now)
        let list = list()
        app.clock.move(to: calendar.at(3, 10, 6, 50))
        list.askToSkip(alarm)
        #expect(list.skipQuestion == nil)
        #expect(list.alertError == .alarmIsActive(alarm))
    }

    @Test(arguments: [
        (.notSaved, "Couldn't Skip Wednesday"), (.active, "Can't Change Work Yet"),
        (.tooManyRings, "Work May Still Ring on Wednesday"), (.notScheduled, "Work May Still Ring on Wednesday")
    ] as [(AlarmServiceError, String)])
    func skippingSaysWhatWentWrong(error: AlarmServiceError, title: String) async throws {
        var service = AlarmService.unexpected
        service.skipNext = { _ async throws(AlarmServiceError) in throw error }
        let alarm = Alarm.sample(name: "Work", weekdays: .everyDay, turnedOnAt: app.clock.now)
        let list = list(service: service)
        list.askToSkip(alarm)
        await list.skip(try #require(list.skipQuestion))
        #expect(list.alertError?.title == title)
        #expect(list.alertError?.message.isEmpty == false)
    }

    @Test(arguments: [
        (.notSaved, "Couldn't Bring Back Wednesday"), (.active, "Too Late to Bring Back These Rings"),
        (.tooManyRings, "Work May Not Ring on Wednesday"), (.notScheduled, "Work May Not Ring on Wednesday")
    ] as [(AlarmServiceError, String)])
    func bringingBackSaysWhatWentWrong(error: AlarmServiceError, title: String) async {
        var service = AlarmService.unexpected
        service.unskip = { _ async throws(AlarmServiceError) in throw error }
        let alarm = Alarm.sample(name: "Work", weekdays: .everyDay, turnedOnAt: app.clock.now, quietUntil: calendar.at(3, 10, 7))
        let list = list(service: service)
        await list.unskip(alarm)
        #expect(list.alertError?.title == title)
        #expect(list.alertError?.message.isEmpty == false)
    }

    // MARK: - The volume tip

    @Test func theTipComesWithTheFirstAlarm() async throws {
        let list = list()
        await list.setup()
        await list.refresh()
        #expect(try await tip() == .waiting)
        _ = try await saved(.sample(turnedOnAt: app.clock.now))
        try await eventually("the tip") { list.isShowingVolumeTip }
    }

    @Test func theTipWaitsUntilTheEditorIsClosed() async throws {
        let list = list()
        await list.setup()
        list.presentNewAlarm()
        _ = try await saved(.sample(turnedOnAt: app.clock.now))
        try await eventually("the new alarm") { list.alarms.count == 1 }
        await list.refresh()
        #expect(try await tip() == .waiting)
        list.isPresentingEditor = false
        await list.refresh()
        #expect(try await tip() == .showing)
    }

    @Test func theTipWaitsWhileAnAlarmCantRingOrIsRinging() async throws {
        _ = try await saved(.sample(turnedOnAt: app.clock.now))
        app.ios.setAllowed(false)
        let list = list()
        await list.setup()
        await list.refresh()
        #expect(try await tip() == .waiting)

        app.ios.setAllowed(true)
        app.clock.move(to: calendar.at(3, 10, 6, 55))
        await list.refresh()
        #expect(try await tip() == .waiting)
        app.clock.move(to: calendar.at(3, 10, 7))
        await list.refresh()
        #expect(try await tip() == .showing)
    }

    @Test func closingTheTipKeepsItAway() async throws {
        _ = try await saved(.sample(turnedOnAt: app.clock.now))
        let list = list()
        await list.setup()
        try await eventually("the tip") { list.isShowingVolumeTip }
        await list.closeVolumeTip()
        try await eventually("the tip to go") { !list.isShowingVolumeTip }
        await list.refresh()
        #expect(try await tip() == .done)
        #expect(list.alertError == nil)
    }

    @Test func aTipThatCantBeClosedSaysSo() async {
        var hints = VolumeHintsRepository.unexpected
        hints.closeTip = { throw Broken() }
        let list = list(hints: hints)
        await list.closeVolumeTip()
        #expect(list.alertError?.title == "Couldn't Close the Volume Tip")
    }

    @Test func openingTheStepsAlsoClosesTheTip() async throws {
        _ = try await saved(.sample(turnedOnAt: app.clock.now))
        let list = list()
        await list.setup()
        try await eventually("the tip") { list.isShowingVolumeTip }
        await list.presentVolumeHelp()
        #expect(list.isPresentingVolumeHelp)
        #expect(try await tip() == .done)
    }

    @Test func theStepsOpenWithoutATipToo() async {
        // Closing one that isn't there would keep it from ever showing.
        let list = list(hints: .unexpected)
        await list.presentVolumeHelp()
        #expect(list.isPresentingVolumeHelp)
    }

    @Test func theAlarmsWorkWithoutTheTip() async throws {
        let alarm = try await saved(.sample(turnedOnAt: app.clock.now))
        let asked = Mutex(false)
        var hints = VolumeHintsRepository.unexpected
        hints.showTip = { throw Broken() }
        hints.hintsStream = {
            asked.withLock { $0 = true }
            return AsyncThrowingStream { $0.finish(throwing: Broken()) }
        }
        let list = list(hints: hints)
        await list.setup()
        try await eventually("the hints to be read") { asked.withLock { $0 } }
        await list.refresh()
        #expect(list.alarms == [alarm])
        #expect(error(of: list) == nil && list.alertError == nil && !list.isShowingVolumeTip)
    }
}
