@testable import Dysania
import Foundation
import Synchronization
import Testing

/// It's 5:00 on 10 March in Dublin.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct ConfigEditorViewModelTests {
    private let app = TestApp(at: Calendar.dublin.at(3, 10, 5))
    private let config = RingConfig(id: UUID(), name: "No Excuses", rings: [90, 0])

    private func editor(
        _ configId: UUID? = nil,
        builtIn: Severity? = nil,
        configs: RingConfigRepository? = nil,
        alarms: AlarmRepository? = nil,
        standards: StandardConfigsRepository? = nil,
        service: AlarmService? = nil
    ) -> ConfigEditorViewModel {
        ConfigEditorViewModel(
            configId: configId,
            builtIn: builtIn,
            repository: configs ?? app.configs,
            alarmRepository: alarms ?? app.alarms,
            standardRepository: standards ?? app.standards,
            service: service ?? app.service
        )
    }

    private func newAlarmPlan() async throws -> RingPlan {
        try await app.standards.fetch().newAlarmPlan(among: app.configs.fetchAll())
    }

    private func failing(with error: AlarmServiceError) -> AlarmService {
        var service = AlarmService.unexpected
        service.saveConfig = { _ async throws(AlarmServiceError) in throw error }
        return service
    }

    // MARK: - Opening

    @Test func aNewConfigNeedsANameAndRings() async {
        let editor = editor()
        #expect(editor.title == "Add Config")
        editor.name = "Soft Start"
        #expect(!editor.canSave)
        await editor.setup()
        #expect(editor.canSave)
        editor.name = " \n"
        #expect(!editor.canSave)
        editor.name = "Soft Start"
        editor.ringSetup.rings = []
        #expect(!editor.canSave)
    }

    @Test func anExistingConfigOpensAsItIs() async throws {
        try await app.service.saveConfig(config)
        let editor = editor(config.id)
        await editor.setup()
        #expect(editor.title == "Edit Config")
        #expect(editor.name == "No Excuses")
        #expect(editor.ringSetup.rings.minutesBefore == [90, 0])
        #expect(editor.ringSetup.mode == .times)
        // One saved without a ring at the time to be up by gets it.
        let late = RingConfig(id: UUID(), name: "Early Only", rings: [30, 10])
        try await app.service.saveConfig(late)
        let other = self.editor(late.id)
        await other.setup()
        #expect(other.ringSetup.rings.minutesBefore == [30, 10, 0])
        // What's changed stays when the screen comes back.
        editor.name = "Changed"
        await editor.setup()
        #expect(editor.name == "Changed")
    }

    @Test func itSaysHowManyAlarmsUseIt() async throws {
        try await app.service.saveConfig(config)
        let unused = editor(config.id)
        await unused.setup()
        #expect(unused.usedByText == nil)
        try await app.service.saveAlarm(.sample(plan: .config(id: config.id), rings: config.rings, turnedOnAt: nil))
        let once = editor(config.id)
        await once.setup()
        #expect(once.usedByText == "Used by 1 alarm")
        try await app.service.saveAlarm(.sample(upBy: .at(9), plan: .config(id: config.id), rings: config.rings, turnedOnAt: nil))
        try await app.service.saveAlarm(.sample(upBy: .at(10), turnedOnAt: nil))
        let twice = editor(config.id)
        await twice.setup()
        #expect(twice.usedByText == "Used by 2 alarms")
    }

    @Test func withoutKnowingWhichAlarmsUseItItDoesntOpen() async throws {
        try await app.service.saveConfig(config)
        var alarms = AlarmRepository.unexpected
        alarms.fetchAllUsingConfig = { _ in throw Broken() }
        let editor = editor(config.id, alarms: alarms)
        await editor.setup()
        guard case .error = editor.viewState else { Issue.record("It opened"); return }
    }

    // MARK: - A built-in one

    @Test func aBuiltInOneOpensWithItsNameAndRings() async throws {
        try await app.service.saveAlarm(.sample(plan: .severity(.mild), turnedOnAt: nil))
        try await app.service.saveAlarm(.sample(upBy: .at(9), plan: .severity(.severe), rings: Severity.severe.rings, turnedOnAt: nil))
        let editor = editor(builtIn: .mild)
        await editor.setup()
        #expect(editor.title == "Edit Config")
        #expect(editor.name == "Mild")
        #expect(editor.ringSetup.rings.minutesBefore == [10, 5, 0])
        #expect(editor.usedByText == "Used by 1 alarm")
    }

    @Test func savingABuiltInOneMakesItYours() async throws {
        let alarm = Alarm.sample(plan: .severity(.mild), turnedOnAt: nil)
        try await app.service.saveAlarm(alarm)
        let editor = editor(builtIn: .mild)
        await editor.setup()
        editor.ringSetup.rings = [DraftRing]([20, 0])
        #expect(await editor.save())
        let stored = try await app.configs.fetchAll()
        #expect(stored.map(\.name) == ["Mild"] && stored.map(\.rings) == [[20, 0]])
        #expect(try await app.standards.fetch().kept == [.standard, .severe])
        #expect(try await app.alarms.fetch(alarm.id)?.plan == .config(id: stored[0].id))
        #expect(try await app.alarms.fetch(alarm.id)?.rings == [20, 0])
    }

    /// iOS didn't take the rings, but it's stored. Saving again changes that config.
    @Test func savingABuiltInOneAgainDoesntAddASecond() async throws {
        app.ios.setRoom(for: 1)
        try await app.service.saveAlarm(.sample(plan: .severity(.mild), rings: [0], turnedOnAt: app.clock.now))
        let editor = editor(builtIn: .mild)
        await editor.setup()
        editor.ringSetup.rings = [DraftRing]([20, 0])
        #expect(await !editor.save())
        #expect(editor.alertError?.title == "No Room for All of These Rings")
        editor.ringSetup.rings = [DraftRing]([0])
        #expect(await editor.save())
        #expect(try await app.configs.fetchAll().map(\.rings) == [[0]])
    }

    @Test func anEditorThatCantBeReadSaysSo() async {
        var configs = RingConfigRepository.unexpected
        configs.fetchAll = { throw Broken() }
        let editor = editor(configs: configs)
        await editor.setup()
        guard case let .error(error) = editor.viewState else { Issue.record("It opened"); return }
        #expect(error.title == "Couldn't Load Your Configs")
        #expect(!editor.canSave)
    }

    // MARK: - Saving

    @Test func aNewConfigIsSavedAsItWasSet() async throws {
        let editor = editor()
        await editor.setup()
        editor.name = "  Soft Start "
        editor.ringSetup.rings = [DraftRing]([15, 0])
        #expect(await editor.save())
        let stored = try await app.configs.fetchAll()
        #expect(stored.map(\.name) == ["Soft Start"])
        #expect(stored.map(\.rings) == [[15, 0]])
    }

    @Test func anEditedConfigStaysTheSameOne() async throws {
        try await app.service.saveConfig(config)
        let alarm = Alarm.sample(plan: .config(id: config.id), rings: config.rings, turnedOnAt: app.clock.now)
        try await app.service.saveAlarm(alarm)
        let editor = editor(config.id)
        await editor.setup()
        editor.ringSetup.rings = [DraftRing]([20, 0])
        // Its own name isn't taken.
        #expect(await editor.save())
        #expect(try await app.configs.fetchAll() == [RingConfig(id: config.id, name: "No Excuses", rings: [20, 0])])
        #expect(try await app.alarms.fetch(alarm.id)?.rings == [20, 0])
    }

    @Test(arguments: ["No Excuses", "no excuses", " NO EXCUSES "])
    func twoConfigsCantHaveTheSameName(name: String) async throws {
        try await app.service.saveConfig(config)
        let editor = editor(service: .unexpected)
        await editor.setup()
        editor.name = name
        #expect(await !editor.save())
        #expect(editor.alertError?.title == "That Name Is Taken")
        #expect(editor.name == name)
    }

    @Test func itCantBeSavedTwiceAtOnce() async {
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        let (started, start) = AsyncStream.makeStream(of: Void.self)
        var service = AlarmService.unexpected
        service.saveConfig = { _ in
            start.yield()
            for await _ in gate { break }
        }
        let editor = editor(service: service)
        await editor.setup()
        editor.name = "Soft Start"
        let saving = Task { await editor.save() }
        for await _ in started { break }
        #expect(!editor.canSave)
        open.finish()
        #expect(await saving.value)
    }

    // MARK: - What went wrong

    @Test(arguments: [
        (.notSaved, "Couldn't Save No Excuses"), (.active, "Can't Change No Excuses Yet"),
        (.tooManyRings, "No Room for All of These Rings"), (.notScheduled, "Alarms Using No Excuses May Not Ring")
    ] as [(AlarmServiceError, String)])
    func aFailedSaveSaysWhatWentWrong(error: AlarmServiceError, title: String) async throws {
        try await app.service.saveConfig(config)
        let editor = editor(config.id, service: failing(with: error))
        await editor.setup()
        #expect(await !editor.save())
        #expect(editor.alertError?.title == title)
        // What was set is still there to try again.
        #expect(editor.canSave && editor.name == "No Excuses")
    }

    @Test func aNewConfigThatIsntSavedSaysSo() async {
        let editor = editor(service: failing(with: .notSaved))
        await editor.setup()
        editor.name = "Soft Start"
        #expect(await !editor.save())
        #expect(editor.alertError?.title == "Couldn't Save Soft Start")
    }

    /// iOS is already full, so every sync fails. No alarm uses the new config, so it has
    /// nothing to do with that.
    @Test func aNewConfigIsSavedOnceWhenIOSHasNoRoom() async throws {
        app.ios.setRoom(for: 2)
        try await app.alarms.save(.sample(turnedOnAt: app.clock.now))
        let editor = editor()
        await editor.setup()
        editor.name = "Soft Start"
        #expect(await editor.save())
        #expect(editor.alertError == nil)
        #expect(try await app.configs.fetchAll().map(\.name) == ["Soft Start"])
    }

    // MARK: - What new alarms start with

    @Test func aNewConfigCanBeTheOneNewAlarmsStartWith() async throws {
        let editor = editor()
        await editor.setup()
        #expect(!editor.isForNewAlarms)
        editor.name = "Soft Start"
        editor.isForNewAlarms = true
        #expect(await editor.save())
        let saved = try #require(try await app.configs.fetchAll().first)
        #expect(try await newAlarmPlan() == .config(id: saved.id))
    }

    @Test func itOpensOnAndGoesBackToStandardWhenTurnedOff() async throws {
        try await app.service.saveConfig(config)
        try await app.standards.setNewAlarmPlan(.config(id: config.id))
        let editor = editor(config.id)
        await editor.setup()
        #expect(editor.isForNewAlarms)
        editor.isForNewAlarms = false
        #expect(await editor.save())
        #expect(try await newAlarmPlan() == .severity(.standard))
    }

    /// Only Save stores it.
    @Test func nothingChangesWithoutSaving() async throws {
        try await app.service.saveConfig(config)
        let editor = editor(config.id)
        await editor.setup()
        editor.isForNewAlarms = true
        #expect(try await newAlarmPlan() == .severity(.standard))
    }

    @Test func aBuiltInOneThatIsChangedCanBecomeIt() async throws {
        let editor = editor(builtIn: .mild)
        await editor.setup()
        #expect(!editor.isForNewAlarms)
        editor.isForNewAlarms = true
        #expect(await editor.save())
        let saved = try #require(try await app.configs.fetchAll().first)
        #expect(try await newAlarmPlan() == .config(id: saved.id))
    }

    @Test func aBuiltInOneThatWasItCanStopBeingIt() async throws {
        try await app.standards.setNewAlarmPlan(.severity(.mild))
        let editor = editor(builtIn: .mild)
        await editor.setup()
        #expect(editor.isForNewAlarms)
        editor.isForNewAlarms = false
        #expect(await editor.save())
        #expect(try await newAlarmPlan() == .severity(.standard))
    }

    @Test func whenOnlyTheConfigIsSavedItSaysSoAndSavingAgainWorks() async throws {
        var standards = app.standards
        let isBroken = Mutex(true)
        standards.setNewAlarmPlan = { [real = app.standards] plan in
            if isBroken.withLock({ $0 }) { throw Broken() }
            try await real.setNewAlarmPlan(plan)
        }
        let editor = editor(standards: standards)
        await editor.setup()
        editor.name = "Soft Start"
        editor.isForNewAlarms = true
        #expect(await !editor.save())
        #expect(editor.alertError?.title == "Couldn't Change New Alarms")
        #expect(editor.alertError?.message == "Soft Start is saved, but new alarms don't start with it yet. Try saving again.")
        #expect(try await newAlarmPlan() == .severity(.standard))
        isBroken.withLock { $0 = false }
        #expect(await editor.save())
        // Not a second one.
        let saved = try await app.configs.fetchAll()
        #expect(saved.count == 1)
        #expect(try await newAlarmPlan() == .config(id: saved[0].id))
    }
}
