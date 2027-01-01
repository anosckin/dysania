import Foundation
import Observation

/// Settings is three sections that have nothing to do with each other, so each has a
/// view model of its own. This one is the screen: it reads what they start with, makes
/// them, and says whether all of it is there.
@MainActor @Observable
final class SettingsViewModel {
    /// Only there once everything is read, so no section is ever shown half loaded.
    struct Sections {
        let configs: ConfigSectionViewModel
        let puzzles: PuzzleSectionsViewModel
        let language: LanguageSectionViewModel
    }

    enum ViewState {
        case idle
        case loading
        case loaded(Sections)
        case error(UserFacingError)
    }

    private(set) var viewState: ViewState = .idle
    /// Only in a copy put on the device from Xcode, so nobody who downloads the app sees it.
    let isShowingDebug: Bool

    private let configRepository: RingConfigRepository
    private let standardRepository: StandardConfigsRepository
    private let puzzleRepository: PuzzleSettingsRepository
    private let alarmRepository: AlarmRepository
    private let makeConfigs: (StandardConfigs, [RingConfig]) -> ConfigSectionViewModel
    private let makePuzzles: (PuzzleSettings, [Alarm]) -> PuzzleSectionsViewModel
    private let makeLanguage: () -> LanguageSectionViewModel

    /// The sections are made here once their data is read. A test says how, to give
    /// them its own dependencies.
    init(
        configRepository: RingConfigRepository = .live(),
        standardRepository: StandardConfigsRepository = .live(),
        puzzleRepository: PuzzleSettingsRepository = .live(),
        alarmRepository: AlarmRepository = .live(),
        install: InstallClient = .live(),
        makeConfigs: @escaping (StandardConfigs, [RingConfig]) -> ConfigSectionViewModel = {
            ConfigSectionViewModel(standardConfigs: $0, configs: $1)
        },
        makePuzzles: @escaping (PuzzleSettings, [Alarm]) -> PuzzleSectionsViewModel = {
            PuzzleSectionsViewModel(settings: $0, alarms: $1)
        },
        makeLanguage: @escaping () -> LanguageSectionViewModel = { LanguageSectionViewModel() }
    ) {
        self.configRepository = configRepository
        self.standardRepository = standardRepository
        self.puzzleRepository = puzzleRepository
        self.alarmRepository = alarmRepository
        isShowingDebug = install.isFromXcode()
        self.makeConfigs = makeConfigs
        self.makePuzzles = makePuzzles
        self.makeLanguage = makeLanguage
    }

    func setup() async {
        guard case .idle = viewState else { return }
        viewState = .loading
        do {
            let sections = try await Sections(
                configs: makeConfigs(standardRepository.fetch(), configRepository.fetchAll()),
                puzzles: makePuzzles(puzzleRepository.fetch(), alarmRepository.fetchAll()),
                language: makeLanguage()
            )
            // With a section that can't be followed, the rest isn't shown either.
            let report: @MainActor () -> Void = { [weak self] in self?.viewState = .error(.settingsNotLoaded) }
            sections.configs.startWatching(onFailure: report)
            sections.puzzles.startWatching(onFailure: report)
            viewState = .loaded(sections)
        } catch {
            viewState = .error(.settingsNotLoaded)
        }
    }
}
