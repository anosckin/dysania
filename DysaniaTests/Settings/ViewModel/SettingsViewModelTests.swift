@testable import Dysania
import Foundation
import Synchronization
import Testing

/// The alarm rings at 6:50, 6:55 and 7:00 on 10 March in Dublin.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct SettingsViewModelTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 9, 22))
    private let config = RingConfig(id: UUID(), name: "No Excuses", rings: [10, 5, 0])

    private func settings(
        configs: RingConfigRepository? = nil,
        standards: StandardConfigsRepository? = nil,
        puzzles: PuzzleSettingsRepository? = nil,
        alarms: AlarmRepository? = nil,
        configService: ConfigService? = nil,
        puzzleService: PuzzleService? = nil,
        voiceOver: FakeVoiceOver = FakeVoiceOver(),
        languages: FakeLanguages = FakeLanguages(),
        isFromXcode: Bool = false
    ) -> SettingsViewModel {
        SettingsViewModel(
            configRepository: configs ?? app.configs,
            standardRepository: standards ?? app.standards,
            puzzleRepository: puzzles ?? app.puzzleSettings,
            alarmRepository: alarms ?? app.alarms,
            configService: configService ?? app.configService,
            puzzleService: puzzleService ?? app.puzzles,
            voiceOver: voiceOver.client,
            languages: languages.client,
            install: InstallClient(isFromXcode: { isFromXcode }),
            time: app.clock.client
        )
    }

    /// Nobody who downloads the app sees it.
    @Test(arguments: [true, false])
    func debugOnlyShowsInACopyFromXcode(isFromXcode: Bool) {
        #expect(settings(isFromXcode: isFromXcode).isShowingDebug == isFromXcode)
    }

    private func loaded(_ settings: SettingsViewModel) async throws {
        await settings.setup()
        try await eventually("the settings") { if case .loaded = settings.viewState { true } else { false } }
    }

    private func title(_ settings: SettingsViewModel) -> String? {
        if case let .error(error) = settings.viewState { error.title } else { nil }
    }

    // MARK: - Loading

    @Test func itLoadsAndFollowsTheConfigs() async throws {
        let soft = RingConfig(id: UUID(), name: "Soft Start", rings: [0])
        try await app.configService.save(soft)
        let settings = settings()
        try await loaded(settings)
        #expect(settings.configs == [soft])
        try await app.configService.save(config)
        try await eventually("the new config") { settings.configs == [config, soft] }
        try await app.configService.delete(soft.id)
        try await eventually("the config to go") { settings.configs == [config] }
    }

    @Test func itLoadsOnlyOnce() async {
        let reads = Mutex(0)
        var configs = app.configs
        configs.fetchAll = { reads.withLock { $0 += 1 }; return [] }
        let settings = settings(configs: configs)
        await settings.setup()
        await settings.setup()
        #expect(reads.withLock { $0 } == 1)
    }

    @Test func whatCantBeReadIsReported() async throws {
        var configs = RingConfigRepository.unexpected
        configs.fetchAll = { throw Broken() }
        var alarms = AlarmRepository.unexpected
        alarms.fetchAll = { throw Broken() }
        for blind in [settings(configs: configs, puzzles: .unexpected, alarms: .unexpected), settings(puzzles: .unexpected, alarms: alarms)] {
            await blind.setup()
            #expect(title(blind) == "Couldn't Load Your Settings")
        }
    }

    /// The puzzles come in fine, but the screen still says that something is missing.
    @Test func whatBreaksLaterIsReportedToo() async throws {
        var configs = app.configs
        configs.configsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        var alarms = app.alarms
        alarms.alarmsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        var puzzles = PuzzleSettingsRepository.unexpected
        puzzles.settingsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        for broken in [settings(configs: configs), settings(alarms: alarms), settings(puzzles: puzzles)] {
            await broken.setup()
            try await eventually("the error") { title(broken) == "Couldn't Load Your Settings" }
            try await app.puzzles.setAmount(broken.puzzles.amount == 3 ? 4 : 3)
            #expect(title(broken) == "Couldn't Load Your Settings")
        }
    }

    @Test func itStopsFollowingWhenItsGone() async throws {
        let ended = Mutex(0)
        var configs = app.configs
        configs.configsStream = { AsyncThrowingStream { $0.onTermination = { _ in ended.withLock { $0 += 1 } } } }
        var alarms = app.alarms
        alarms.alarmsStream = { AsyncThrowingStream { $0.onTermination = { _ in ended.withLock { $0 += 1 } } } }
        var puzzles = PuzzleSettingsRepository.unexpected
        puzzles.settingsStream = { AsyncThrowingStream { $0.onTermination = { _ in ended.withLock { $0 += 1 } } } }
        var settings: SettingsViewModel? = settings(configs: configs, puzzles: puzzles, alarms: alarms)
        await settings?.setup()
        weak let gone = settings
        settings = nil
        try await eventually("the settings to go") { gone == nil }
        try await eventually("the streams to end") { ended.withLock { $0 } == 3 }
    }

    // MARK: - Configs

    @Test func theEditorOpensForANewConfigOrThatOne() {
        let settings = settings()
        settings.presentEdit(id: config.id)
        #expect(settings.isPresentingConfigEditor && settings.editingConfigId == config.id)
        settings.isPresentingConfigEditor = false
        settings.presentNewConfig()
        #expect(settings.isPresentingConfigEditor && settings.editingConfigId == nil)
    }

    @Test func aBuiltInConfigOpensTooButNotStandard() {
        let settings = settings()
        settings.presentEdit(.standard)
        #expect(!settings.isPresentingConfigEditor)
        settings.presentEdit(.mild)
        #expect(settings.isPresentingConfigEditor && settings.editingStandard == .mild && settings.editingConfigId == nil)
        settings.isPresentingConfigEditor = false
        settings.presentEdit(id: config.id)
        #expect(settings.editingStandard == nil)
    }

    @Test func deletingAConfigKeepsTheRingsOfItsAlarms() async throws {
        let alarm = Alarm.sample(plan: .config(id: config.id), turnedOnAt: app.clock.now)
        try await app.configService.save(config)
        try await app.service.saveAlarm(alarm)
        let settings = settings()
        await settings.delete(config)
        #expect(try await app.configs.fetchAll().isEmpty)
        #expect(try await app.alarms.fetch(alarm.id)?.rings == [10, 5, 0])
        #expect(settings.alertError == nil)
    }

    @Test(arguments: [(.notSaved, "Couldn't Delete No Excuses"), (.active, "Can't Change No Excuses Yet")] as [(AlarmServiceError, String)])
    func aConfigThatIsStillThereSaysWhy(error: AlarmServiceError, title: String) async {
        let settings = settings(configService: failing(with: error))
        await settings.delete(config)
        #expect(settings.alertError?.title == title)
    }

    /// It's gone, and its alarms keep the rings that iOS already has.
    @Test(arguments: [.tooManyRings, .notScheduled] as [AlarmServiceError])
    func aDeletedConfigHasNothingToReport(error: AlarmServiceError) async {
        let settings = settings(configService: failing(with: error))
        await settings.delete(config)
        #expect(settings.alertError == nil)
    }

    @Test func theBuiltInConfigsComeFirstAndCanBeRemoved() async throws {
        let settings = settings()
        try await loaded(settings)
        #expect(settings.standards == [.standard, .mild, .severe])
        await settings.remove(.mild)
        try await eventually("mild to go") { settings.standards == [.standard, .severe] }
        #expect(settings.alertError == nil)
    }

    @Test func theOnesThatWereRemovedStayRemoved() async throws {
        try await app.configService.removeStandard(.severe)
        let settings = settings()
        try await loaded(settings)
        #expect(settings.standards == [.standard, .mild])
    }

    // MARK: - What new alarms start with

    @Test func newAlarmsStartWithWhatIsPicked() async throws {
        try await app.configService.save(config)
        let settings = settings()
        try await loaded(settings)
        #expect(settings.newAlarmPlan == .severity(.standard))
        await settings.setNewAlarmPlan(.config(id: config.id))
        try await eventually("the pick") { settings.newAlarmPlan == .config(id: config.id) }
        #expect(settings.alertError == nil)
    }

    @Test func newAlarmsGoBackToStandardWhenTheirConfigIsDeleted() async throws {
        try await app.configService.save(config)
        try await app.standards.setNewAlarmPlan(.config(id: config.id))
        let settings = settings()
        try await loaded(settings)
        #expect(settings.newAlarmPlan == .config(id: config.id))
        await settings.delete(config)
        try await eventually("standard") { settings.newAlarmPlan == .severity(.standard) }
    }

    @Test func aPickThatIsNotSavedSaysWhatNewAlarmsStillStartWith() async throws {
        var standards = app.standards
        standards.setNewAlarmPlan = { _ in throw Broken() }
        let settings = settings(standards: standards)
        try await loaded(settings)
        await settings.setNewAlarmPlan(.severity(.severe))
        #expect(settings.alertError?.title == "Couldn't Change the Default")
        #expect(settings.alertError?.message == "It's still Standard. Try picking it again.")
        #expect(settings.newAlarmPlan == .severity(.standard))
    }

    @Test(arguments: [(.notSaved, "Couldn't Delete Mild"), (.active, "Can't Change Mild Yet")] as [(AlarmServiceError, String)])
    func aBuiltInConfigThatIsStillThereSaysWhy(error: AlarmServiceError, title: String) async {
        let settings = settings(configService: failing(with: error))
        await settings.remove(.mild)
        #expect(settings.alertError?.title == title)
    }

    private func failing(with error: AlarmServiceError) -> ConfigService {
        var service = ConfigService.unexpected
        service.removeStandard = { _ async throws(AlarmServiceError) in throw error }
        service.delete = { _ async throws(AlarmServiceError) in throw error }
        return service
    }

    // MARK: - Puzzles

    @Test func aPuzzleThatIsTakenOutCanBeAddedAgain() async throws {
        let settings = settings()
        try await loaded(settings)
        #expect(settings.otherPuzzles == [.numbersAndLetters, .oneLine, .whichSide, .rememberSquares])
        #expect(settings.isMine(.movingDots) && !settings.isMine(.oneLine))
        await settings.remove(.movingDots)
        try await eventually("Moving Dots to go") { settings.otherPuzzles.contains(.movingDots) }
        #expect(settings.alertError == nil)
    }

    @Test(arguments: PuzzleKind.allCases)
    func withoutVoiceOverAPuzzleJustOpens(kind: PuzzleKind) async {
        let settings = settings()
        await settings.open(kind)
        #expect(settings.trying == kind && settings.confirming == nil)
    }

    /// Before the puzzle and not after, because it can't be solved without seeing it.
    @Test(arguments: PuzzleKind.allCases)
    func withVoiceOverItAsksFirstIfItDoesntWork(kind: PuzzleKind) async {
        let settings = settings(voiceOver: FakeVoiceOver(isOn: true))
        await settings.open(kind)
        let needsSight = [.movingDots, .oneLine].contains(kind)
        #expect(settings.confirming == (needsSight ? kind : nil))
        #expect(settings.trying == (needsSight ? nil : kind))
    }

    @Test func theLastPuzzleCantBeRemoved() async throws {
        let settings = settings()
        try await loaded(settings)
        for kind in [PuzzleKind.missingNumber, .movingDots] { await settings.remove(kind) }
        try await eventually("one to be left") { settings.puzzles.kinds == [.rememberNumbers] }
        #expect(!settings.canRemovePuzzle)
    }

    @Test func theAmountChanges() async throws {
        let settings = settings()
        try await loaded(settings)
        await settings.setAmount(4)
        try await eventually("the amount") { settings.puzzles.amount == 4 }
    }

    @Test func oneKindGetsItsOwnAmountAndLosesItAgain() async throws {
        let settings = settings()
        try await loaded(settings)
        await settings.setOwnAmount(.movingDots, 1)
        try await eventually("its own amount") { settings.puzzles.amount(for: .movingDots) == 1 }
        #expect(settings.puzzles.amount(for: .missingNumber) == 2)
        await settings.setOwnAmount(.movingDots, nil)
        try await eventually("the amount of the others") { settings.puzzles.amount(for: .movingDots) == 2 }
        #expect(settings.alertError == nil)
    }

    @Test func thePuzzlesAreLockedFromTheFirstRingToTheLast() async throws {
        try await app.service.saveAlarm(.sample(turnedOnAt: app.clock.now))
        let settings = settings()
        try await loaded(settings)
        #expect(!settings.arePuzzlesLocked(at: calendar.at(3, 10, 6, 49)))
        #expect(settings.arePuzzlesLocked(at: calendar.at(3, 10, 6, 50)))
        #expect(!settings.arePuzzlesLocked(at: calendar.at(3, 10, 7)))
        // The screen was open since before the first ring.
        app.clock.move(to: calendar.at(3, 10, 6, 51))
        await settings.setAmount(1)
        #expect(settings.alertError == .puzzlesAreLocked)
        settings.alertError = nil
        await settings.setOwnAmount(.movingDots, 1)
        #expect(settings.alertError == .puzzlesAreLocked)
        settings.alertError = nil
        await settings.remove(.movingDots)
        #expect(settings.alertError == .puzzlesAreLocked)
        settings.alertError = nil
        await settings.setPuzzlesOn(false)
        #expect(settings.alertError == .puzzlesCantTurnOff)
        #expect(settings.puzzles == .defaultValue)
    }

    @Test func thePuzzlesTurnOffAndOn() async throws {
        let settings = settings()
        try await loaded(settings)
        #expect(settings.puzzles.isOn)
        await settings.setPuzzlesOn(false)
        try await eventually("the puzzles to be off") { !settings.puzzles.isOn }
        await settings.setPuzzlesOn(true)
        try await eventually("the puzzles to be on") { settings.puzzles.isOn }
        #expect(settings.alertError == nil)
    }

    @Test func whatCouldntBeSavedIsReported() async throws {
        var service = PuzzleService.unexpected
        service.setOn = { _ async throws(PuzzleServiceError) in throw .notSaved }
        service.remove = { _ async throws(PuzzleServiceError) in throw .notSaved }
        service.setAmount = { _ async throws(PuzzleServiceError) in throw .notSaved }
        service.setOwnAmount = { _, _ async throws(PuzzleServiceError) in throw .notSaved }
        let settings = settings(puzzleService: service)
        await settings.setPuzzlesOn(false)
        #expect(settings.alertError?.title == "Couldn't Turn Off the Puzzles")
        await settings.setPuzzlesOn(true)
        #expect(settings.alertError?.title == "Couldn't Turn On the Puzzles")
        await settings.remove(.oneLine)
        #expect(settings.alertError?.title == "Couldn't Remove One Line")
        await settings.setAmount(9)
        #expect(settings.alertError?.title == "Couldn't Change How Many to Solve")
        #expect(settings.alertError?.message.contains("2") == true)
        await settings.setOwnAmount(.movingDots, 9)
        #expect(settings.alertError?.title == "Couldn't Change Moving Dots")
        #expect(settings.alertError?.message.contains("2") == true)
    }

    // MARK: - Language

    @Test func itShowsTheLanguageThatWasPicked() async throws {
        let settings = settings(languages: FakeLanguages(chosen: .spanish, shown: .spanish))
        try await loaded(settings)
        #expect(settings.language == .spanish)
        #expect(settings.languageChange == nil)
    }

    @Test func aNewLanguageNeedsTheAppReopened() async throws {
        let settings = settings()
        try await loaded(settings)
        #expect(settings.language == nil)
        settings.setLanguage(.georgian)
        #expect(settings.language == .georgian)
        #expect(settings.languageChange == LanguageChange(picked: .georgian, language: .georgian, needsReopen: true))
        #expect(settings.languageChange?.title(deviceName: "iPhone") == "Reopen Dysania to Change the Language")
        #expect(settings.languageChange?.message?.contains("ქართული") == true)
        // Back to the one it's in. It still says so, or it looks like nothing happened.
        settings.setLanguage(.english)
        #expect(settings.language == .english)
        #expect(settings.languageChange == LanguageChange(picked: .english, language: .english, needsReopen: false))
        #expect(settings.languageChange?.title(deviceName: "iPhone") == "Language Changed to English")
        #expect(settings.languageChange?.message == nil)
        // Named the way the list names it, not by the language the device happens to be in.
        settings.setLanguage(nil)
        #expect(settings.languageChange == LanguageChange(picked: nil, language: .english, needsReopen: false))
        #expect(settings.languageChange?.title(deviceName: "iPad") == "Language Changed to Same as iPad")
    }

    @Test func followingTheDeviceNeedsTheAppReopenedWhenItsInAnotherLanguage() async throws {
        let settings = settings(languages: FakeLanguages(chosen: .georgian, shown: .georgian, device: .spanish))
        try await loaded(settings)
        settings.setLanguage(nil)
        #expect(settings.language == nil)
        // The device's, which is the one it will open in.
        #expect(settings.languageChange == LanguageChange(picked: nil, language: .spanish, needsReopen: true))
    }
}
