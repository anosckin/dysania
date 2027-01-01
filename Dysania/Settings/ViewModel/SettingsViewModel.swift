import Foundation
import Observation

/// Settings is three sections that have nothing to do with each other, so each has a
/// view model of its own. This one is the screen: whether all of it is there.
@MainActor @Observable
final class SettingsViewModel {
    enum ViewState {
        case idle
        case loading
        case loaded
        case error(UserFacingError)
    }

    let configs: ConfigSectionViewModel
    let puzzles: PuzzleSectionsViewModel
    let language: LanguageSectionViewModel
    /// Only in a copy put on the device from Xcode, so nobody who downloads the app sees it.
    let isShowingDebug: Bool

    init(
        configs: ConfigSectionViewModel = ConfigSectionViewModel(),
        puzzles: PuzzleSectionsViewModel = PuzzleSectionsViewModel(),
        language: LanguageSectionViewModel = LanguageSectionViewModel(),
        install: InstallClient = .live()
    ) {
        self.configs = configs
        self.puzzles = puzzles
        self.language = language
        isShowingDebug = install.isFromXcode()
    }

    /// One state for the whole screen. With a section missing, the rest isn't shown either.
    var viewState: ViewState {
        switch (configs.viewState, puzzles.viewState) {
        case let (.error(error), _), let (_, .error(error)): .error(error)
        case (.loaded, .loaded): .loaded
        case (.idle, .idle): .idle
        default: .loading
        }
    }

    func setup() async {
        await configs.setup()
        await puzzles.setup()
    }
}
