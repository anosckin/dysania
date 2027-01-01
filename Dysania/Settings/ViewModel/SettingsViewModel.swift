import Foundation
import Observation

/// What picking a language did. It only shows once the app is opened again, unless
/// it's the one the app is in.
struct LanguageChange: Equatable {
    /// `nil` when it follows the device.
    let picked: AppLanguage?
    /// The one the app opens in next.
    let language: AppLanguage
    let needsReopen: Bool

    /// Names what was picked, the way the list does. `deviceName` is iPhone or iPad.
    func title(deviceName: String) -> String {
        if needsReopen { return String(localized: "Reopen Dysania to Change the Language") }
        guard let picked else {
            return String(localized: "Language Changed to Same as \(deviceName)", comment: "The argument is iPhone or iPad.")
        }
        return String(localized: "Language Changed to \(picked.name)")
    }

    var message: String? {
        needsReopen ? String(localized: "It switches to \(language.name) the next time you open it.") : nil
    }
}

/// The configs and the puzzles, which are the same for every alarm.
@MainActor @Observable
final class SettingsViewModel {
    enum ViewState {
        case idle
        case loading
        case loaded
        case error(UserFacingError)
    }

    private(set) var viewState: ViewState = .idle
    /// Only in a copy put on the device from Xcode, so nobody who downloads the app sees it.
    let isShowingDebug: Bool
    private var standardConfigs = StandardConfigs.defaultValue
    private(set) var configs: [RingConfig] = []
    private(set) var puzzles = PuzzleSettings.defaultValue
    private(set) var alarms: [Alarm] = []
    var isPresentingConfigEditor = false
    private(set) var editingConfigId: UUID?
    /// A built-in one, which has no id.
    private(set) var editingStandard: Severity?
    /// The puzzle being tried out.
    var trying: PuzzleKind?
    /// Has to be seen to be solved, and VoiceOver is on. Asks before it opens.
    var confirming: PuzzleKind?
    var alertError: UserFacingError?
    /// `nil` while it follows the device.
    private(set) var language: AppLanguage?
    /// Set every time one is picked, also when it's the one the app is in. Without an
    /// answer, going back to it looks like it didn't take.
    var languageChange: LanguageChange?

    private static let loadError = UserFacingError(
        title: String(localized: "Couldn't Load Your Settings"),
        message: String(localized: "Dysania couldn't read your configs and puzzles. Your alarms still ring. Close the app and open it again.")
    )

    private let configRepository: RingConfigRepository
    private let standardRepository: StandardConfigsRepository
    private let puzzleRepository: PuzzleSettingsRepository
    private let alarmRepository: AlarmRepository
    private let alarmService: AlarmService
    private let puzzleService: PuzzleService
    private let voiceOver: VoiceOverClient
    private let languages: LanguageClient
    private let time: TimeClient
    private var watchers: [Task<Void, Never>] = []

    init(
        configRepository: RingConfigRepository = .live(),
        standardRepository: StandardConfigsRepository = .live(),
        puzzleRepository: PuzzleSettingsRepository = .live(),
        alarmRepository: AlarmRepository = .live(),
        alarmService: AlarmService = DependencyContainer.shared.alarms,
        puzzleService: PuzzleService = DependencyContainer.shared.puzzles,
        voiceOver: VoiceOverClient = .live(),
        languages: LanguageClient = .live(),
        install: InstallClient = .live(),
        time: TimeClient = .live()
    ) {
        self.configRepository = configRepository
        self.standardRepository = standardRepository
        self.puzzleRepository = puzzleRepository
        self.alarmRepository = alarmRepository
        self.alarmService = alarmService
        self.puzzleService = puzzleService
        self.voiceOver = voiceOver
        self.languages = languages
        isShowingDebug = install.isFromXcode()
        self.time = time
    }

    func setup() async {
        guard case .idle = viewState else { return }
        viewState = .loading
        readLanguage()
        do {
            standardConfigs = try await standardRepository.fetch()
            configs = try await configRepository.fetchAll()
            alarms = try await alarmRepository.fetchAll()
        } catch {
            viewState = .error(Self.loadError)
            return
        }
        startWatching()
    }

    // MARK: - Configs

    /// The built-in ones that are still offered.
    var standards: [Severity] {
        standardConfigs.kept
    }

    /// What a new alarm starts with, also one that Siri adds.
    var newAlarmPlan: RingPlan {
        standardConfigs.newAlarmPlan(among: configs)
    }

    private func name(of plan: RingPlan) -> String {
        switch plan {
        case let .severity(severity): severity.name
        case let .config(id): configs.first { $0.id == id }?.name ?? ""
        case .custom: String(localized: "Custom")
        }
    }

    func setNewAlarmPlan(_ plan: RingPlan) async {
        do {
            try await standardRepository.setNewAlarmPlan(plan)
        } catch {
            alertError = UserFacingError(
                title: String(localized: "Couldn't Change the Default"),
                message: String(localized: "It's still \(name(of: newAlarmPlan)). Try picking it again.")
            )
        }
    }

    func presentNewConfig() {
        editingConfigId = nil
        editingStandard = nil
        isPresentingConfigEditor = true
    }

    func presentEdit(id: UUID) {
        editingConfigId = id
        editingStandard = nil
        isPresentingConfigEditor = true
    }

    /// Standard always stays as it is.
    func presentEdit(_ severity: Severity) {
        guard severity.canBeRemoved else { return }
        editingConfigId = nil
        editingStandard = severity
        isPresentingConfigEditor = true
    }

    func delete(_ config: RingConfig) async {
        do throws(AlarmServiceError) {
            try await alarmService.deleteConfig(config.id)
        } catch .notSaved {
            alertError = UserFacingError(
                title: String(localized: "Couldn't Delete \(config.name)"),
                message: String(localized: "It's still in your list. Try deleting it again.")
            )
        } catch .active {
            alertError = .configIsActive(name: config.name)
        } catch {
            // Quiet on purpose: the config is gone, and the alarms that used
            // it keep the same rings.
        }
    }

    func remove(_ severity: Severity) async {
        do throws(AlarmServiceError) {
            try await alarmService.removeStandardConfig(severity)
        } catch .notSaved {
            alertError = UserFacingError(
                title: String(localized: "Couldn't Delete \(severity.name)"),
                message: String(localized: "It's still in your list. Try deleting it again.")
            )
        } catch .active {
            alertError = .configIsActive(name: severity.name)
        } catch {
            // Quiet on purpose: it's off the list, and the alarms that used
            // it keep the same rings.
        }
    }

    // MARK: - Puzzles

    /// The ones that can still be added.
    var otherPuzzles: [PuzzleKind] {
        PuzzleKind.allCases.filter { !puzzles.kinds.contains($0) }
    }

    var canRemovePuzzle: Bool {
        puzzles.kinds.count > 1
    }

    /// The puzzles can't change while an alarm has rings to go.
    func arePuzzlesLocked(at now: Date) -> Bool {
        alarms.contains { $0.isActive(at: now, calendar: time.calendar()) }
    }

    func isMine(_ kind: PuzzleKind) -> Bool {
        puzzles.kinds.contains(kind)
    }

    /// To try it, or to solve it and add it.
    func open(_ kind: PuzzleKind) async {
        if !kind.worksWithVoiceOver, await voiceOver.isOn() {
            confirming = kind
        } else {
            trying = kind
        }
    }

    func setPuzzlesOn(_ isOn: Bool) async {
        do throws(PuzzleServiceError) {
            try await puzzleService.setOn(isOn)
        } catch {
            alertError = switch error {
            case .active: .puzzlesCantTurnOff
            case .notSaved: isOn
                ? UserFacingError(
                    title: String(localized: "Couldn't Turn On the Puzzles"),
                    message: String(localized: "They're still off. Try turning them on again.")
                )
                : UserFacingError(
                    title: String(localized: "Couldn't Turn Off the Puzzles"),
                    message: String(localized: "They're still on. Try turning them off again.")
                )
            }
        }
    }

    func remove(_ kind: PuzzleKind) async {
        do throws(PuzzleServiceError) {
            try await puzzleService.remove(kind)
        } catch {
            alertError = switch error {
            case .active: .puzzlesAreLocked
            case .notSaved: UserFacingError(
                    title: String(localized: "Couldn't Remove \(kind.name)"),
                    message: String(localized: "It can still come up in the morning. Try removing it again.")
                )
            }
        }
    }

    func setAmount(_ amount: Int) async {
        do throws(PuzzleServiceError) {
            try await puzzleService.setAmount(amount)
        } catch {
            alertError = switch error {
            case .active: .puzzlesAreLocked
            case .notSaved: UserFacingError(
                    title: String(localized: "Couldn't Change How Many to Solve"),
                    message: String(localized: "It's still \(puzzles.amount). Try changing it again.")
                )
            }
        }
    }

    /// With `nil` it follows the others again.
    func setOwnAmount(_ kind: PuzzleKind, _ amount: Int?) async {
        do throws(PuzzleServiceError) {
            try await puzzleService.setOwnAmount(kind, amount)
        } catch {
            alertError = switch error {
            case .active: .puzzlesAreLocked
            case .notSaved: UserFacingError(
                    title: String(localized: "Couldn't Change \(kind.name)"),
                    message: String(localized: "It's still \(puzzles.amount(for: kind)) to solve. Try changing it again.")
                )
            }
        }
    }

    // MARK: - Language

    func setLanguage(_ language: AppLanguage?) {
        languages.choose(language)
        readLanguage()
        let next = languages.next()
        languageChange = LanguageChange(picked: language, language: next, needsReopen: next != languages.shown())
    }

    /// Read back and not kept from what was picked, so the screen shows what iOS has.
    private func readLanguage() {
        language = languages.chosen()
    }

    // MARK: - Watching

    private func startWatching() {
        watch(configRepository.configsStream) { $0.configs = $1 }
        watch(standardRepository.standardsStream) { $0.standardConfigs = $1 }
        watch(alarmRepository.alarmsStream) { $0.alarms = $1 }
        watch(puzzleRepository.settingsStream) {
            $0.puzzles = $1
            // Not after one of the others has failed.
            if case .loading = $0.viewState { $0.viewState = .loaded }
        }
    }

    private func watch<Value: Sendable>(
        _ stream: @escaping @Sendable () async -> AsyncThrowingStream<Value, Error>,
        onChange: @escaping (SettingsViewModel, Value) -> Void
    ) {
        watchers.append(Task { [weak self] in
            do {
                for try await value in await stream() {
                    guard let self else { return }
                    onChange(self, value)
                }
            } catch {
                self?.viewState = .error(Self.loadError)
            }
        })
    }

    isolated deinit {
        watchers.forEach { $0.cancel() }
    }
}
