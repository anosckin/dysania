import Foundation
import Observation

@MainActor @Observable
final class PuzzleListViewModel {
    enum ViewState {
        case idle
        case loading
        case loaded
        case error(UserFacingError)
    }

    private(set) var viewState: ViewState = .idle
    private(set) var settings = PuzzleSettings.defaultValue
    private(set) var alarms: [Alarm] = []
    /// The one being tried out.
    var trying: PuzzleKind?
    var alertError: UserFacingError?

    private static let loadError = UserFacingError(
        title: "Couldn't Load Your Puzzles",
        message: "Dysania couldn't read them. Your alarms still ring. Close the app and open it again."
    )

    private let repository: PuzzleSettingsRepository
    private let alarmRepository: AlarmRepository
    private let service: PuzzleService
    private let time: TimeClient
    private var settingsWatcher: Task<Void, Never>?
    private var alarmsWatcher: Task<Void, Never>?

    init(
        repository: PuzzleSettingsRepository = .live(),
        alarmRepository: AlarmRepository = .live(),
        service: PuzzleService = DependencyContainer.shared.puzzles,
        time: TimeClient = .live()
    ) {
        self.repository = repository
        self.alarmRepository = alarmRepository
        self.service = service
        self.time = time
    }

    /// The ones that can still be added.
    var others: [PuzzleKind] {
        PuzzleKind.allCases.filter { !settings.kinds.contains($0) }
    }

    var canRemove: Bool {
        settings.kinds.count > 1
    }

    func setup() async {
        guard case .idle = viewState else { return }
        viewState = .loading
        do {
            alarms = try await alarmRepository.fetchAll()
        } catch {
            viewState = .error(Self.loadError)
            return
        }
        startWatchingAlarms()
        startWatchingSettings()
    }

    /// The puzzles can't change while an alarm has rings to go.
    func isLocked(at now: Date) -> Bool {
        alarms.contains { $0.isActive(at: now, calendar: time.calendar()) }
    }

    func isMine(_ kind: PuzzleKind) -> Bool {
        settings.kinds.contains(kind)
    }

    func remove(_ kind: PuzzleKind) async {
        do throws(PuzzleServiceError) {
            try await service.remove(kind)
        } catch {
            alertError = switch error {
            case .active: .puzzlesAreLocked
            case .notSaved: UserFacingError(
                    title: "Couldn't Remove \(kind.name)",
                    message: "It can still come up in the morning. Try removing it again."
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
                    title: "Couldn't Change How Many to Solve",
                    message: "It's still \(settings.amount). Try changing it again."
                )
            }
        }
    }

    private func startWatchingSettings() {
        settingsWatcher?.cancel()
        settingsWatcher = Task { [weak self, repository] in
            do {
                for try await settings in await repository.settingsStream() {
                    self?.settings = settings
                    self?.viewState = .loaded
                }
            } catch {
                self?.viewState = .error(Self.loadError)
            }
        }
    }

    private func startWatchingAlarms() {
        alarmsWatcher?.cancel()
        alarmsWatcher = Task { [weak self, alarmRepository] in
            do {
                for try await alarms in await alarmRepository.alarmsStream() {
                    self?.alarms = alarms
                }
            } catch {
                self?.viewState = .error(Self.loadError)
            }
        }
    }

    isolated deinit {
        settingsWatcher?.cancel()
        alarmsWatcher?.cancel()
    }
}
