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

    /// What's open over the list. One value, so it can't be two things at once.
    enum Sheet: Hashable, Identifiable {
        case newAlarm
        case alarm(id: UUID)
        case volumeHelp

        var id: Self {
            self
        }
    }

    var sheet: Sheet?
    /// Set while asking whether to skip.
    var skipQuestion: SkipQuestion?
    var alertError: UserFacingError?
    var permissionError: UserFacingError?

    struct SkipQuestion: Equatable {
        let alarm: Alarm
        let day: String
        let explanation: String
    }

    private static let loadError = UserFacingError(
        title: String(localized: "Couldn't Load Your Alarms"),
        message: String(localized: "Dysania couldn't read your saved alarms. The ones that are on should still ring. Close the app and open it again.")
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
    func refresh() async {
        refreshIsAllowed()
        await showVolumeTip()
    }

    private func refreshIsAllowed() {
        isAllowed = service.isAllowed()
    }

    // MARK: - Alarm volume

    func presentVolumeHelp() async {
        sheet = .volumeHelp
        guard isShowingVolumeTip else { return }
        // Quiet on purpose: the steps are open, and that's all the tip was for.
        try? await hintsRepository.closeTip()
    }

    func closeVolumeTip() async {
        do {
            try await hintsRepository.closeTip()
        } catch {
            alertError = UserFacingError(
                title: String(localized: "Couldn't Close the Volume Tip"),
                message: String(localized: "It's still under your alarms. Try closing it again.")
            )
        }
    }

    /// Waits until there's an alarm that can ring, and until it's in sight.
    private func showVolumeTip() async {
        let now = time.now()
        let calendar = time.calendar()
        guard case .loaded = viewState,
              !alarms.isEmpty,
              sheet == nil,
              !isBlocked(at: now),
              !alarms.contains(where: { $0.isActive(at: now, calendar: calendar) }) else { return }
        // Quiet on purpose: it's only a tip, and the line above it stays.
        try? await hintsRepository.showTip()
    }

    // MARK: - Alarms

    /// Alarms look like they're on, but iOS won't let them ring.
    func isBlocked(at now: Date) -> Bool {
        !isAllowed && alarms.contains { $0.isOn(at: now, calendar: time.calendar()) }
    }

    func planName(of alarm: Alarm) -> String {
        switch alarm.plan {
        case let .severity(severity): severity.name
        case let .config(id): configs.first { $0.id == id }?.name ?? String(localized: "Custom")
        case .custom: String(localized: "Custom")
        }
    }

    func presentNewAlarm() {
        sheet = .newAlarm
    }

    func presentEdit(_ alarm: Alarm) {
        guard !alarm.isActive(at: time.now(), calendar: time.calendar()) else {
            alertError = .alarmIsActive(alarm)
            return
        }
        sheet = .alarm(id: alarm.id)
    }

    func setOn(_ isOn: Bool, _ alarm: Alarm) async {
        if isOn {
            await turnOn(alarm)
        } else {
            await turnOff(alarm)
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
                    title: String(localized: "Couldn't Turn On \(alarm.label)"),
                    message: String(localized: "It's still off. Try turning it on again.")
                )
            case .active:
                .alarmIsActive(alarm)
            case .tooManyRings:
                UserFacingError(
                    title: String(localized: "No Room for All of \(alarm.label)'s Rings"),
                    message: String(localized: "iOS won't take any more alarms. Turn off or delete one, then turn this one off and on again.")
                )
            case .notScheduled:
                UserFacingError(
                    title: String(localized: "\(alarm.label) May Not Ring"),
                    message: String(localized: "It's on, but iOS didn't take all of its rings. Turn it off and on again.")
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
                    title: String(localized: "Couldn't Turn Off \(alarm.label)"),
                    message: String(localized: "It will still ring. Try turning it off again.")
                )
            case .active:
                .alarmIsActive(alarm)
            case .tooManyRings, .notScheduled:
                UserFacingError(
                    title: String(localized: "\(alarm.label) May Still Ring"),
                    message: String(localized: "It's off, but iOS may not have dropped all of its rings. Turn it on and off again.")
                )
            }
        }
    }

    // MARK: - Skipping once

    /// Asks first, because one press would quietly take a morning's rings away.
    func askToSkip(_ alarm: Alarm) {
        let now = time.now()
        let calendar = time.calendar()
        guard let day = alarm.skipDay(at: now, calendar: calendar),
              let explanation = alarm.skipExplanation(at: now, calendar: calendar) else {
            // It started ringing while the button was showing.
            alertError = .alarmIsActive(alarm)
            return
        }
        skipQuestion = SkipQuestion(alarm: alarm, day: day, explanation: explanation)
    }

    func skip(_ question: SkipQuestion) async {
        let alarm = question.alarm
        do throws(AlarmServiceError) {
            try await service.skipNext(alarm.id)
        } catch {
            alertError = switch error {
            case .notSaved:
                UserFacingError(
                    title: String(localized: "Couldn't Skip \(question.day)"),
                    message: String(localized: "\(alarm.label) will still ring on \(question.day). Try skipping it again.")
                )
            case .active:
                .alarmIsActive(alarm)
            case .tooManyRings, .notScheduled:
                UserFacingError(
                    title: String(localized: "\(alarm.label) May Still Ring on \(question.day)"),
                    message: String(localized: "It's skipped, but iOS may not have dropped all of its rings. Close Dysania and open it again.")
                )
            }
        }
    }

    func unskip(_ alarm: Alarm) async {
        let day = alarm.skippedDay(at: time.now(), calendar: time.calendar()) ?? String(localized: "That Day")
        do throws(AlarmServiceError) {
            try await service.unskip(alarm.id)
        } catch {
            alertError = switch error {
            case .notSaved:
                UserFacingError(
                    title: String(localized: "Couldn't Bring Back \(day)"),
                    message: String(localized: "\(alarm.label) is still skipping it. Try again.")
                )
            case .active:
                UserFacingError(
                    title: String(localized: "Too Late to Bring Back These Rings"),
                    message: String(localized: "The first of them would have gone off already. To hear the rest, turn \(alarm.label) off and on again.")
                )
            case .tooManyRings, .notScheduled:
                UserFacingError(
                    title: String(localized: "\(alarm.label) May Not Ring on \(day)"),
                    message: String(localized: "It's no longer skipped, but iOS didn't take all of its rings. Turn it off and on again.")
                )
            }
        }
    }

    func delete(_ alarm: Alarm) async {
        do throws(AlarmServiceError) {
            try await service.delete(alarm.id)
        } catch {
            alertError = switch error {
            case .notSaved:
                UserFacingError(
                    title: String(localized: "Couldn't Delete \(alarm.label)"),
                    message: String(localized: "It's still in your list. Try deleting it again.")
                )
            case .active:
                .alarmIsActive(alarm)
            case .tooManyRings, .notScheduled:
                UserFacingError(
                    title: String(localized: "\(alarm.label) May Still Ring"),
                    message: String(localized: "It's deleted, but iOS may not have dropped all of its rings. Close Dysania and open it again.")
                )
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
                    await self?.showVolumeTip()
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
