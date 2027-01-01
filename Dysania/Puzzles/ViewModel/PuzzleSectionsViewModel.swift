import Foundation
import Observation

/// The puzzles in Settings, which are the same for every alarm.
@MainActor @Observable
final class PuzzleSectionsViewModel {
    private(set) var settings: PuzzleSettings
    private var alarms: [Alarm]
    /// The puzzle being tried out.
    var trying: PuzzleKind?
    /// Has to be seen to be solved, and VoiceOver is on. Asks before it opens.
    var confirming: PuzzleKind?
    var alertError: UserFacingError?

    private let repository: PuzzleSettingsRepository
    private let alarmRepository: AlarmRepository
    private let service: PuzzleService
    private let voiceOver: VoiceOverClient
    private let time: TimeClient
    private var settingsWatcher: Task<Void, Never>?
    private var alarmsWatcher: Task<Void, Never>?

    /// Settings reads what it starts with and hands it over, so this is never
    /// there without its puzzles.
    init(
        settings: PuzzleSettings,
        alarms: [Alarm],
        repository: PuzzleSettingsRepository = .live(),
        alarmRepository: AlarmRepository = .live(),
        service: PuzzleService = DependencyContainer.shared.puzzles,
        voiceOver: VoiceOverClient = .live(),
        time: TimeClient = .live()
    ) {
        self.settings = settings
        self.alarms = alarms
        self.repository = repository
        self.alarmRepository = alarmRepository
        self.service = service
        self.voiceOver = voiceOver
        self.time = time
    }

    /// The ones that can still be added.
    var otherPuzzles: [PuzzleKind] {
        PuzzleKind.allCases.filter { !settings.kinds.contains($0) }
    }

    var canRemovePuzzle: Bool {
        settings.kinds.count > 1
    }

    /// The puzzles can't change while an alarm has rings to go.
    func isLocked(at now: Date) -> Bool {
        alarms.contains { $0.isActive(at: now, calendar: time.calendar()) }
    }

    func isMine(_ kind: PuzzleKind) -> Bool {
        settings.kinds.contains(kind)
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
            try await service.setOn(isOn)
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
            try await service.remove(kind)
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
            try await service.setAmount(amount)
        } catch {
            alertError = switch error {
            case .active: .puzzlesAreLocked
            case .notSaved: UserFacingError(
                    title: String(localized: "Couldn't Change How Many to Solve"),
                    message: String(localized: "It's still \(settings.amount). Try changing it again.")
                )
            }
        }
    }

    /// With `nil` it follows the others again.
    func setOwnAmount(_ kind: PuzzleKind, _ amount: Int?) async {
        do throws(PuzzleServiceError) {
            try await service.setOwnAmount(kind, amount)
        } catch {
            alertError = switch error {
            case .active: .puzzlesAreLocked
            case .notSaved: UserFacingError(
                    title: String(localized: "Couldn't Change \(kind.name)"),
                    message: String(localized: "It's still \(settings.amount(for: kind)) to solve. Try changing it again.")
                )
            }
        }
    }

    // MARK: - Watching

    /// Follows what changes from here on. A stream that breaks is for the screen to
    /// report, because the whole of Settings is missing something then.
    func startWatching(onFailure: @escaping @MainActor () -> Void) {
        settingsWatcher?.cancel()
        settingsWatcher = Task { [weak self, repository] in
            do {
                for try await settings in await repository.settingsStream() {
                    self?.settings = settings
                }
            } catch {
                onFailure()
            }
        }
        alarmsWatcher?.cancel()
        alarmsWatcher = Task { [weak self, alarmRepository] in
            do {
                for try await alarms in await alarmRepository.alarmsStream() {
                    self?.alarms = alarms
                }
            } catch {
                onFailure()
            }
        }
    }

    isolated deinit {
        settingsWatcher?.cancel()
        alarmsWatcher?.cancel()
    }
}
