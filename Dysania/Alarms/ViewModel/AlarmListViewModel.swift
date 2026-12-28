import Foundation
import Observation

@MainActor @Observable
final class AlarmListViewModel {
    enum ViewState {
        case idle
        case loading
        case loaded
        case error(UserFacingError)
    }

    private(set) var viewState: ViewState = .idle
    /// By the time to be up by.
    private(set) var alarms: [Alarm] = []
    private var configs: [RingConfig] = []
    private var isAllowed = true
    private(set) var isShowingVolumeTip = false

    var isPresentingEditor = false
    var isPresentingVolumeHelp = false
    private(set) var editingAlarmId: UUID?
    var alertError: UserFacingError?
    var permissionError: UserFacingError?

    private static let loadError = UserFacingError(
        title: "Couldn't Load Your Alarms",
        message: "Dysania couldn't read your saved alarms. The ones that are on should still ring. Close the app and open it again."
    )

    private let repository: AlarmRepository
    private let configRepository: RingConfigRepository
    private let hintsRepository: VolumeHintsRepository
    private let service: AlarmService
    private let time: TimeClient
    private var alarmsWatcher: Task<Void, Never>?
    private var configsWatcher: Task<Void, Never>?
    private var hintsWatcher: Task<Void, Never>?

    init(
        repository: AlarmRepository = .live(),
        configRepository: RingConfigRepository = .live(),
        hintsRepository: VolumeHintsRepository = .live(),
        service: AlarmService = DependencyContainer.shared.alarms,
        time: TimeClient = .live()
    ) {
        self.repository = repository
        self.configRepository = configRepository
        self.hintsRepository = hintsRepository
        self.service = service
        self.time = time
    }

    func setup() async {
        guard case .idle = viewState else { return }
        viewState = .loading
        refreshIsAllowed()
        do {
            configs = try await configRepository.fetchAll()
            alarms = try await repository.fetchAll()
        } catch {
            viewState = .error(Self.loadError)
            return
        }
        viewState = .loaded
        startWatchingAlarms()
        startWatchingConfigs()
        startWatchingHints()
    }

    /// Back on this screen, from the editor or from outside the app.
    func refresh() {
        refreshIsAllowed()
        showVolumeTip()
    }

    private func refreshIsAllowed() {
        isAllowed = service.isAllowed()
    }

    // MARK: - Alarm volume

    func presentVolumeHelp() {
        isPresentingVolumeHelp = true
        guard isShowingVolumeTip else { return }
        Task {
            // Quiet on purpose: the steps are open, and that's all the tip was for.
            try? await hintsRepository.closeTip()
        }
    }

    func closeVolumeTip() {
        Task {
            do {
                try await hintsRepository.closeTip()
            } catch {
                alertError = UserFacingError(
                    title: "Couldn't Close the Volume Tip",
                    message: "It's still under your alarms. Try closing it again."
                )
            }
        }
    }

    /// Waits until there's an alarm that can ring, and until it's in sight.
    private func showVolumeTip() {
        let now = time.now()
        let calendar = time.calendar()
        guard case .loaded = viewState,
              !alarms.isEmpty,
              !isPresentingEditor,
              !isBlocked(at: now),
              !alarms.contains(where: { $0.isActive(at: now, calendar: calendar) }) else { return }
        Task {
            // Quiet on purpose: it's only a tip, and the line above it stays.
            try? await hintsRepository.showTip()
        }
    }

    // MARK: - Alarms

    /// Alarms look like they're on, but iOS won't let them ring.
    func isBlocked(at now: Date) -> Bool {
        !isAllowed && alarms.contains { $0.isOn(at: now, calendar: time.calendar()) }
    }

    func planName(of alarm: Alarm) -> String {
        switch alarm.plan {
        case let .severity(severity): severity.name
        case let .config(id): configs.first { $0.id == id }?.name ?? "Custom"
        case .custom: "Custom"
        }
    }

    func presentNewAlarm() {
        editingAlarmId = nil
        isPresentingEditor = true
    }

    func presentEdit(_ alarm: Alarm) {
        guard !alarm.isActive(at: time.now(), calendar: time.calendar()) else {
            alertError = .alarmIsActive(alarm)
            return
        }
        editingAlarmId = alarm.id
        isPresentingEditor = true
    }

    func setOn(_ isOn: Bool, _ alarm: Alarm) {
        Task {
            if isOn {
                await turnOn(alarm)
            } else {
                await turnOff(alarm)
            }
        }
    }

    private func turnOn(_ alarm: Alarm) async {
        guard await requestPermission() else { return }
        do throws(AlarmServiceError) {
            try await service.turnOn(alarm.id)
        } catch {
            alertError = switch error {
            case .notSaved:
                UserFacingError(
                    title: "Couldn't Turn On \(alarm.upBy.text)",
                    message: "It's still off. Try turning it on again."
                )
            case .active:
                .alarmIsActive(alarm)
            case .tooManyRings:
                UserFacingError(
                    title: "No Room for All of \(alarm.upBy.text)'s Rings",
                    message: "iOS won't take any more alarms. Turn off or delete one, then turn this one off and on again."
                )
            case .notScheduled:
                UserFacingError(
                    title: "\(alarm.upBy.text) May Not Ring",
                    message: "It's on, but iOS didn't take all of its rings. Turn it off and on again."
                )
            }
        }
    }

    private func turnOff(_ alarm: Alarm) async {
        do throws(AlarmServiceError) {
            try await service.turnOff(alarm.id)
        } catch {
            alertError = switch error {
            case .notSaved:
                UserFacingError(
                    title: "Couldn't Turn Off \(alarm.upBy.text)",
                    message: "It will still ring. Try turning it off again."
                )
            case .active:
                .alarmIsActive(alarm)
            case .tooManyRings, .notScheduled:
                UserFacingError(
                    title: "\(alarm.upBy.text) May Still Ring",
                    message: "It's off, but iOS may not have dropped all of its rings. Turn it on and off again."
                )
            }
        }
    }

    func delete(_ alarm: Alarm) {
        Task {
            do throws(AlarmServiceError) {
                try await service.delete(alarm.id)
            } catch {
                alertError = switch error {
                case .notSaved:
                    UserFacingError(
                        title: "Couldn't Delete \(alarm.upBy.text)",
                        message: "It's still in your list. Try deleting it again."
                    )
                case .active:
                    .alarmIsActive(alarm)
                case .tooManyRings, .notScheduled:
                    UserFacingError(
                        title: "\(alarm.upBy.text) May Still Ring",
                        message: "It's deleted, but iOS may not have dropped all of its rings. Close Dysania and open it again."
                    )
                }
            }
        }
    }

    private func requestPermission() async -> Bool {
        do {
            let isAllowed = try await service.requestPermission()
            refreshIsAllowed()
            if !isAllowed { permissionError = .alarmsNotAllowed }
            return isAllowed
        } catch {
            permissionError = .couldNotAskForAlarms
            return false
        }
    }

    private func startWatchingAlarms() {
        alarmsWatcher?.cancel()
        alarmsWatcher = Task { [weak self, repository] in
            do {
                for try await alarms in await repository.alarmsStream() {
                    self?.alarms = alarms
                    self?.showVolumeTip()
                }
            } catch {
                self?.viewState = .error(Self.loadError)
            }
        }
    }

    private func startWatchingConfigs() {
        configsWatcher?.cancel()
        configsWatcher = Task { [weak self, configRepository] in
            do {
                for try await configs in await configRepository.configsStream() {
                    self?.configs = configs
                }
            } catch {
                self?.viewState = .error(Self.loadError)
            }
        }
    }

    private func startWatchingHints() {
        hintsWatcher?.cancel()
        hintsWatcher = Task { [weak self, hintsRepository] in
            do {
                for try await hints in await hintsRepository.hintsStream() {
                    self?.isShowingVolumeTip = hints.tip == .showing
                }
            } catch {
                // Not worth an error: the alarms work without the tip.
                self?.isShowingVolumeTip = false
            }
        }
    }

    isolated deinit {
        alarmsWatcher?.cancel()
        configsWatcher?.cancel()
        hintsWatcher?.cancel()
    }
}
