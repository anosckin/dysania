@testable import Dysania
import Foundation
import Testing

/// The screen as a whole. Each section has tests of its own.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct SettingsViewModelTests {
    private let app = TestApp(at: Calendar.dublin.at(3, 9, 22))

    private func settings(
        configs: RingConfigRepository? = nil,
        alarms: AlarmRepository? = nil,
        isFromXcode: Bool = false
    ) -> SettingsViewModel {
        SettingsViewModel(
            configs: ConfigSectionViewModel(
                configRepository: configs ?? app.configs, standardRepository: app.standards, service: app.configService
            ),
            puzzles: PuzzleSectionsViewModel(
                repository: app.puzzleSettings,
                alarmRepository: alarms ?? app.alarms,
                service: app.puzzles,
                voiceOver: FakeVoiceOver().client,
                time: app.clock.client
            ),
            language: LanguageSectionViewModel(languages: FakeLanguages().client),
            install: InstallClient(isFromXcode: { isFromXcode })
        )
    }

    private func title(_ settings: SettingsViewModel) -> String? {
        if case let .error(error) = settings.viewState { error.title } else { nil }
    }

    /// Nobody who downloads the app sees it.
    @Test(arguments: [true, false])
    func debugOnlyShowsInACopyFromXcode(isFromXcode: Bool) {
        #expect(settings(isFromXcode: isFromXcode).isShowingDebug == isFromXcode)
    }

    @Test func itsThereOnceEverySectionIs() async {
        let settings = settings()
        guard case .idle = settings.viewState else { Issue.record("Not idle"); return }
        await settings.setup()
        guard case .loaded = settings.viewState else { Issue.record("Not loaded"); return }
        #expect(settings.configs.standards == [.standard, .mild, .severe])
        #expect(settings.puzzles.settings == .defaultValue)
    }

    /// With the configs or the puzzles missing, the rest isn't shown either.
    @Test func oneSectionThatCantBeReadIsReportedForTheScreen() async {
        var configs = app.configs
        configs.fetchAll = { throw Broken() }
        var alarms = app.alarms
        alarms.fetchAll = { throw Broken() }
        for blind in [settings(configs: configs), settings(alarms: alarms)] {
            await blind.setup()
            #expect(title(blind) == "Couldn't Load Your Settings")
        }
    }

    /// The puzzles come in fine, but the screen still says that something is missing.
    @Test func oneSectionThatBreaksLaterIsReportedToo() async throws {
        var configs = app.configs
        configs.configsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        let settings = settings(configs: configs)
        await settings.setup()
        try await eventually("the error") { title(settings) == "Couldn't Load Your Settings" }
    }
}
