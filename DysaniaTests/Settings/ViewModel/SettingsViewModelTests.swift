@testable import Dysania
import Foundation
import Synchronization
import Testing

/// The screen as a whole: it reads what the sections start with and makes them. Each
/// section has tests of its own.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct SettingsViewModelTests {
    private let app = TestApp(at: Calendar.dublin.at(3, 9, 22))
    private let config = RingConfig(id: UUID(), name: "No Excuses", rings: [10, 5, 0])

    private func settings(
        configs: RingConfigRepository? = nil,
        standards: StandardConfigsRepository? = nil,
        puzzles: PuzzleSettingsRepository? = nil,
        alarms: AlarmRepository? = nil,
        isFromXcode: Bool = false
    ) -> SettingsViewModel {
        let app = app
        let configs = configs ?? app.configs
        let standards = standards ?? app.standards
        let puzzles = puzzles ?? app.puzzleSettings
        let alarms = alarms ?? app.alarms
        return SettingsViewModel(
            configRepository: configs,
            standardRepository: standards,
            puzzleRepository: puzzles,
            alarmRepository: alarms,
            install: InstallClient(isFromXcode: { isFromXcode }),
            makeConfigs: {
                ConfigSectionViewModel(
                    standardConfigs: $0, configs: $1, configRepository: configs, standardRepository: standards, service: app.configService
                )
            },
            makePuzzles: {
                PuzzleSectionsViewModel(
                    settings: $0, alarms: $1, repository: puzzles, alarmRepository: alarms, service: app.puzzles,
                    voiceOver: FakeVoiceOver().client, time: app.clock.client
                )
            },
            makeLanguage: { LanguageSectionViewModel(languages: FakeLanguages().client) }
        )
    }

    private func sections(_ settings: SettingsViewModel) -> SettingsViewModel.Sections? {
        if case let .loaded(sections) = settings.viewState { sections } else { nil }
    }

    private func title(_ settings: SettingsViewModel) -> String? {
        if case let .error(error) = settings.viewState { error.title } else { nil }
    }

    /// Nobody who downloads the app sees it.
    @Test(arguments: [true, false])
    func debugOnlyShowsInACopyFromXcode(isFromXcode: Bool) {
        #expect(settings(isFromXcode: isFromXcode).isShowingDebug == isFromXcode)
    }

    @Test func theSectionsStartWithWhatIsStored() async throws {
        try await app.configService.save(config)
        try await app.configService.removeStandard(.severe)
        try await app.puzzles.setAmount(4)
        try await app.service.saveAlarm(.sample(turnedOnAt: app.clock.now))
        let settings = settings()
        guard case .idle = settings.viewState else { Issue.record("It started by itself"); return }
        await settings.setup()
        let sections = try #require(sections(settings))
        #expect(sections.configs.configs == [config])
        #expect(sections.configs.standards == [.standard, .mild])
        #expect(sections.puzzles.settings.amount == 4)
        #expect(sections.puzzles.isLocked(at: Calendar.dublin.at(3, 10, 6, 52)))
    }

    /// They're made once, and then each follows its own part.
    @Test func theSectionsFollowWhatChanges() async throws {
        let settings = settings()
        await settings.setup()
        let sections = try #require(sections(settings))
        try await app.configService.save(config)
        try await app.puzzles.setAmount(4)
        try await eventually("the config") { sections.configs.configs == [config] }
        try await eventually("the amount") { sections.puzzles.settings.amount == 4 }
        #expect(self.sections(settings)?.configs === sections.configs)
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

    /// With any part missing, the rest isn't shown either.
    @Test func whatCantBeReadIsReported() async {
        var configs = app.configs
        configs.fetchAll = { throw Broken() }
        var standards = app.standards
        standards.fetch = { throw Broken() }
        var puzzles = app.puzzleSettings
        puzzles.fetch = { throw Broken() }
        var alarms = app.alarms
        alarms.fetchAll = { throw Broken() }
        for blind in [settings(configs: configs), settings(standards: standards), settings(puzzles: puzzles), settings(alarms: alarms)] {
            await blind.setup()
            #expect(title(blind) == "Couldn't Load Your Settings")
        }
    }

    /// The rest comes in fine, but the screen still says that something is missing.
    @Test func whatBreaksLaterIsReportedToo() async throws {
        var configs = app.configs
        configs.configsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        var alarms = app.alarms
        alarms.alarmsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        for broken in [settings(configs: configs), settings(alarms: alarms)] {
            await broken.setup()
            try await eventually("the error") { title(broken) == "Couldn't Load Your Settings" }
            try await app.puzzles.setAmount(try await app.puzzleSettings.fetch().amount == 3 ? 4 : 3)
            #expect(title(broken) == "Couldn't Load Your Settings")
        }
    }

    @Test func theSectionsGoWithTheScreen() async throws {
        var settings: SettingsViewModel? = settings()
        await settings?.setup()
        weak let configs = settings.flatMap(sections)?.configs
        weak let puzzles = settings.flatMap(sections)?.puzzles
        #expect(configs != nil && puzzles != nil)
        settings = nil
        try await eventually("the sections to go") { configs == nil && puzzles == nil }
    }
}
