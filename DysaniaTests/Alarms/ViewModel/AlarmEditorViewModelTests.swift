@testable import Dysania
import Foundation
import Testing

/// It's 5:00 on Wednesday 10 March in Dublin.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct AlarmEditorViewModelTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 10, 5))
    private let config = RingConfig(id: UUID(), name: "No Excuses", rings: [90, 30, 0])

    private func editor(
        _ alarmId: UUID? = nil,
        alarms: AlarmRepository? = nil,
        configs: RingConfigRepository? = nil,
        service: AlarmService? = nil
    ) -> AlarmEditorViewModel {
        AlarmEditorViewModel(
            alarmId: alarmId,
            repository: alarms ?? app.alarms,
            configRepository: configs ?? app.configs,
            standardRepository: app.standards,
            service: service ?? app.service,
            time: app.clock.client
        )
    }

    /// One whose save fails that way.
    private func editor(_ alarmId: UUID? = nil, failingWith error: AlarmServiceError) async -> AlarmEditorViewModel {
        var service = AlarmService.unexpected
        service.requestPermission = { true }
        service.saveAlarm = { _ async throws(AlarmServiceError) in throw error }
        service.saveConfig = { _ async throws(AlarmServiceError) in throw error }
        let editor = editor(alarmId, service: service)
        await editor.setup()
        return editor
    }

    private func isLoaded(_ editor: AlarmEditorViewModel) -> Bool {
        if case .loaded = editor.viewState { true } else { false }
    }

    // MARK: - Opening

    @Test func aNewAlarmStartsAtSevenAndModerate() async {
        let editor = editor()
        #expect(editor.title == "Add Alarm")
        #expect(!editor.canSave)
        await editor.setup()
        #expect(isLoaded(editor) && editor.canSave)
        #expect(editor.upBy == .at(7))
        #expect(editor.weekdays.isEmpty)
        #expect(editor.plan == .severity(.standard))
        #expect(editor.ringSetup.rings.minutesBefore == Severity.standard.rings)
    }

    @Test func aNewAlarmStartsWithTheConfigPickedForNewAlarms() async throws {
        try await app.service.saveConfig(config)
        try await app.standards.setNewAlarmPlan(.config(id: config.id))
        let editor = editor()
        await editor.setup()
        #expect(editor.plan == .config(id: config.id))
        #expect(editor.ringSetup.rings.minutesBefore == [90, 30, 0])
        // Not after it's deleted.
        try await app.service.deleteConfig(config.id)
        let later = self.editor()
        await later.setup()
        #expect(later.plan == .severity(.standard))
        #expect(later.ringSetup.rings.minutesBefore == Severity.standard.rings)
    }

    @Test func anExistingAlarmOpensAsItIs() async throws {
        try await app.standards.setNewAlarmPlan(.severity(.severe))
        let alarm = Alarm.sample(upBy: .at(6, 15), weekdays: .workdays, plan: .custom, rings: [40, 0], turnedOnAt: nil)
        try await app.alarms.save(alarm)
        let editor = editor(alarm.id)
        await editor.setup()
        #expect(editor.title == "Edit Alarm")
        #expect(editor.upBy == .at(6, 15))
        #expect(editor.weekdays == .workdays)
        #expect(editor.plan == .custom)
        #expect(editor.ringSetup.rings.minutesBefore == [40, 0])
    }

    /// Set by hand, the time to be up by always rings.
    @Test func ringsSetByHandGetTheOneAtTheTimeToBeUpBy() async throws {
        let custom = Alarm.sample(plan: .custom, rings: [40, 20], turnedOnAt: nil)
        let config = RingConfig(id: UUID(), name: "Early Only", rings: [30, 10])
        let using = Alarm.sample(upBy: .at(9), plan: .config(id: config.id), rings: config.rings, turnedOnAt: nil)
        try await app.service.saveConfig(config)
        try await app.alarms.save(custom)
        try await app.alarms.save(using)
        let first = editor(custom.id)
        await first.setup()
        #expect(first.ringSetup.rings.minutesBefore == [40, 20, 0])
        // An alarm that follows a config has the config's rings, as they are.
        let second = editor(using.id)
        await second.setup()
        #expect(second.ringSetup.rings.minutesBefore == [30, 10])
        second.pick(.custom)
        #expect(second.ringSetup.rings.minutesBefore == [30, 10, 0])
    }

    @Test func openingItAgainKeepsWhatWasChanged() async {
        let editor = editor()
        await editor.setup()
        editor.upBy = .at(5)
        await editor.setup()
        #expect(editor.upBy == .at(5))
    }

    @Test func anEditorThatCantBeReadSaysWhat() async {
        var alarms = AlarmRepository.unexpected
        alarms.fetch = { _ in throw Broken() }
        var configs = RingConfigRepository.unexpected
        configs.fetchAll = { throw Broken() }
        for (editor, title) in [
            (editor(configs: configs), "Couldn't Load Your Configs"),
            (editor(UUID(), configs: configs), "Couldn't Open This Alarm"),
            (editor(UUID(), alarms: alarms), "Couldn't Open This Alarm")
        ] {
            await editor.setup()
            guard case let .error(error) = editor.viewState else { Issue.record("It opened"); continue }
            #expect(error.title == title)
            #expect(!editor.canSave)
        }
    }

    // MARK: - Picking rings

    @Test func severitiesComeFirstThenConfigsThenCustom() async throws {
        let soft = RingConfig(id: UUID(), name: "Soft Start", rings: [0])
        try await app.service.saveConfig(soft)
        try await app.service.saveConfig(config)
        let editor = editor()
        await editor.setup()
        #expect(editor.plans.map(editor.name) == ["Standard", "Mild", "Severe", "No Excuses", "Soft Start", "Custom"])
    }

    @Test func aBuiltInOneThatWasRemovedIsntOffered() async throws {
        try await app.service.removeStandardConfig(.severe)
        let editor = editor()
        await editor.setup()
        #expect(editor.plans.map(editor.name) == ["Standard", "Mild", "Custom"])
    }

    @Test func pickingAPlanTakesItsRings() async throws {
        try await app.service.saveConfig(config)
        let editor = editor()
        await editor.setup()
        editor.pick(.severity(.severe))
        #expect(editor.ringSetup.rings.minutesBefore == Severity.severe.rings)
        editor.pick(.config(id: config.id))
        #expect(editor.plan == .config(id: config.id))
        #expect(editor.ringSetup.rings.minutesBefore == [90, 30, 0])
        // Custom starts from what was showing.
        editor.pick(.custom)
        #expect(editor.plan == .custom)
        #expect(editor.ringSetup.rings.minutesBefore == [90, 30, 0])
    }

    @Test func withoutRingsItCantBeSaved() async {
        let editor = editor()
        await editor.setup()
        editor.pick(.custom)
        editor.ringSetup.rings = []
        #expect(!editor.canSave)
        editor.ringSetup.rings.put(DraftRing(minutesBefore: 5))
        #expect(editor.canSave)
    }

    // MARK: - Saving

    @Test func aNewAlarmIsSavedAsItWasSet() async throws {
        let editor = editor()
        await editor.setup()
        editor.upBy = .at(6, 30)
        editor.weekdays = [.friday]
        editor.pick(.severity(.mild))
        #expect(await editor.save())
        let stored = try #require(try await app.alarms.fetchAll().first)
        #expect(stored == .sample(
            id: stored.id, upBy: .at(6, 30), weekdays: [.friday], rings: Severity.mild.rings, turnedOnAt: app.clock.now
        ))
        #expect(app.ios.rings.count == 3)
        #expect(editor.alertError == nil && editor.permissionError == nil)
    }

    @Test func theNameIsSavedWithoutTheSpacesAroundIt() async throws {
        let editor = editor()
        await editor.setup()
        #expect(editor.name.isEmpty)
        editor.name = "  Gym \n"
        #expect(await editor.save())
        let stored = try #require(try await app.alarms.fetchAll().first)
        #expect(stored.name == "Gym")

        let again = self.editor(stored.id)
        await again.setup()
        #expect(again.name == "Gym")
        again.name = " "
        #expect(await again.save())
        #expect(try await app.alarms.fetch(stored.id)?.name == "")
    }

    @Test func anEditedAlarmStaysTheSameOneAndIsOn() async throws {
        let alarm = Alarm.sample(turnedOnAt: nil)
        try await app.alarms.save(alarm)
        let editor = editor(alarm.id)
        await editor.setup()
        editor.upBy = .at(8)
        #expect(await editor.save())
        #expect(try await app.alarms.fetchAll() == [.sample(id: alarm.id, upBy: .at(8), turnedOnAt: app.clock.now)])
    }

    @Test func itCantBeSavedTwiceAtOnce() async {
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        let (started, start) = AsyncStream.makeStream(of: Void.self)
        var service = AlarmService.unexpected
        service.requestPermission = { true }
        service.saveAlarm = { _ in
            start.yield()
            for await _ in gate { break }
        }
        let editor = editor(service: service)
        await editor.setup()
        let saving = Task { await editor.save() }
        for await _ in started { break }
        #expect(!editor.canSave)
        open.finish()
        #expect(await saving.value)
        #expect(editor.canSave)
    }

    // MARK: - After "I'm Up"

    @Test func aRepeatingAlarmStaysQuietWhenItsEdited() async throws {
        let alarm = Alarm.sample(weekdays: .everyDay, turnedOnAt: calendar.at(3, 1, 12), quietUntil: calendar.at(3, 10, 7))
        try await app.alarms.save(alarm)
        let editor = editor(alarm.id)
        await editor.setup()
        editor.weekdays = .workdays
        #expect(await editor.save())
        #expect(try await app.alarms.fetch(alarm.id)?.quietUntil == calendar.at(3, 10, 7))
    }

    /// It says "Today" and rings today, so it also has to lock and offer "I'm Up".
    @Test func anAlarmThatNowRingsOnceIsntQuiet() async throws {
        let alarm = Alarm.sample(weekdays: .everyDay, turnedOnAt: calendar.at(3, 1, 12), quietUntil: calendar.at(3, 10, 7))
        try await app.alarms.save(alarm)
        let editor = editor(alarm.id)
        await editor.setup()
        editor.weekdays = []
        #expect(await editor.save())
        let stored = try #require(try await app.alarms.fetch(alarm.id))
        #expect(app.ios.schedules == [.once(.at(6, 50)), .once(.at(6, 55)), .once(.at(7))])
        #expect(stored.isActive(at: calendar.at(3, 10, 6, 52), calendar: calendar))
    }

    // MARK: - Not allowed to ring

    @Test func withoutPermissionNothingIsSaved() async {
        var service = AlarmService.unexpected
        service.requestPermission = { false }
        let denied = editor(service: service)
        await denied.setup()
        #expect(await !denied.save())
        #expect(denied.permissionError == .alarmsNotAllowed)
        #expect(denied.canSave)

        service.requestPermission = { throw Broken() }
        let failed = editor(service: service)
        await failed.setup()
        #expect(await !failed.save())
        #expect(failed.permissionError == .couldNotAskForAlarms)
    }

    // MARK: - What went wrong

    @Test(arguments: [
        (.active, "Can't Change This Alarm Yet"), (.tooManyRings, "No Room for All of These Rings"), (.notScheduled, "May Not Ring")
    ] as [(AlarmServiceError, String)])
    func aFailedSaveSaysWhatWentWrong(error: AlarmServiceError, title: String) async {
        let editor = await editor(failingWith: error)
        #expect(await !editor.save())
        #expect(editor.alertError?.title.contains(title) == true)
        #expect(editor.canSave)
    }

    @Test func whatWasntSavedIsNamed() async throws {
        let new = await editor(failingWith: .notSaved)
        new.upBy = .at(6, 45)
        #expect(await !new.save())
        #expect(new.alertError?.title == "Couldn't Add \(ClockTime.at(6, 45).text)")
        // What was set is still there to try again.
        #expect(new.upBy == .at(6, 45))

        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        try await app.alarms.save(alarm)
        let existing = await editor(alarm.id, failingWith: .notSaved)
        #expect(await !existing.save())
        #expect(existing.alertError?.title == "Your Changes Weren't Saved")
    }

    @Test func savingAgainAfterIOSHadNoRoomDoesntAddASecondAlarm() async throws {
        app.ios.setRoom(for: 2)
        let editor = editor()
        await editor.setup()
        #expect(await !editor.save())
        #expect(try await app.alarms.fetchAll().count == 1)
        editor.pick(.custom)
        editor.ringSetup.rings = [DraftRing]([10, 0])
        #expect(await editor.save())
        #expect(try await app.alarms.fetchAll().map(\.rings) == [[10, 0]])
    }

    // MARK: - Saving the rings as a config

    @Test func customRingsBecomeAConfigThatIsPicked() async throws {
        try await app.service.saveConfig(config)
        let editor = editor()
        await editor.setup()
        editor.pick(.custom)
        editor.ringSetup.rings = [DraftRing]([20, 0])
        editor.configName = "  Easy Does It "
        await editor.saveAsConfig()
        let stored = try #require(try await app.configs.fetchAll().first)
        #expect(stored.name == "Easy Does It" && stored.rings == [20, 0])
        #expect(editor.plan == .config(id: stored.id))
        #expect(editor.plans.map(editor.name) == ["Standard", "Mild", "Severe", "Easy Does It", "No Excuses", "Custom"])
        #expect(editor.configName.isEmpty && editor.alertError == nil)
    }

    @Test(arguments: [("  ", "Your Config Needs a Name"), (" no excuses", "That Name Is Taken")])
    func aConfigNeedsANameOfItsOwn(name: String, title: String) async throws {
        try await app.service.saveConfig(config)
        let editor = editor()
        await editor.setup()
        editor.pick(.custom)
        editor.configName = name
        await editor.saveAsConfig()
        #expect(editor.alertError?.title == title)
        #expect(editor.configName == name)
        #expect(editor.plan == .custom)
        #expect(try await app.configs.fetchAll() == [config])
    }

    @Test func aConfigThatIsntSavedKeepsItsName() async {
        let editor = await editor(failingWith: .notSaved)
        editor.pick(.custom)
        editor.configName = "Soft Start"
        await editor.saveAsConfig()
        #expect(editor.alertError?.title == "Couldn't Save Soft Start")
        #expect(editor.configName == "Soft Start")
        #expect(editor.plan == .custom)
        #expect(editor.plans.count == 4)
    }

    /// No alarm uses it yet, so what iOS has isn't about this.
    @Test(arguments: [.tooManyRings, .notScheduled] as [AlarmServiceError])
    func aNewConfigDoesntReportAboutOtherAlarms(error: AlarmServiceError) async {
        let editor = await editor(failingWith: error)
        editor.pick(.custom)
        editor.configName = "Soft Start"
        await editor.saveAsConfig()
        #expect(editor.alertError == nil)
        #expect(editor.name(of: editor.plan) == "Soft Start")
    }
}
