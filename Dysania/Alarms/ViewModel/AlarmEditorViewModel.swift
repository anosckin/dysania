import Foundation
import Observation

@MainActor @Observable
final class AlarmEditorViewModel {
    enum ViewState {
        case idle
        case loading
        case loaded
        case error(UserFacingError)
    }

    private(set) var viewState: ViewState = .idle
    private var isSaving = false

    var name = ""
    var upBy = ClockTime(hour: 7, minute: 0)
    var weekdays: Set<Weekday> = []
    private(set) var plan: RingPlan = .severity(.standard)
    var ringSetup = RingSetup(Severity.standard.rings)
    var configName = ""

    private var configs: [RingConfig] = []
    private var standards = Severity.allCases
    private var quietUntil: Date?
    var alertError: UserFacingError?
    var permissionError: UserFacingError?

    /// `nil` while the alarm is new. Set once it's stored, so saving again after
    /// iOS didn't take it updates it instead of adding a second one.
    private var alarmId: UUID?
    private let isNew: Bool
    private let repository: AlarmRepository
    private let configRepository: RingConfigRepository
    private let standardRepository: StandardConfigsRepository
    private let service: AlarmService
    private let time: TimeClient

    init(
        alarmId: UUID?,
        repository: AlarmRepository = .live(),
        configRepository: RingConfigRepository = .live(),
        standardRepository: StandardConfigsRepository = .live(),
        service: AlarmService = DependencyContainer.shared.alarms,
        time: TimeClient = .live()
    ) {
        self.alarmId = alarmId
        isNew = alarmId == nil
        self.repository = repository
        self.configRepository = configRepository
        self.standardRepository = standardRepository
        self.service = service
        self.time = time
    }

    var title: String {
        isNew ? String(localized: "Add Alarm") : String(localized: "Edit Alarm")
    }

    var canSave: Bool {
        guard case .loaded = viewState else { return false }
        return !ringSetup.rings.isEmpty && !isSaving
    }

    var plans: [RingPlan] {
        standards.map(RingPlan.severity) + configs.map { .config(id: $0.id) } + [.custom]
    }

    func name(of plan: RingPlan) -> String {
        switch plan {
        case let .severity(severity): severity.name
        case let .config(id): configs.first { $0.id == id }?.name ?? ""
        case .custom: String(localized: "Custom")
        }
    }

    func setup() async {
        guard case .idle = viewState else { return }
        viewState = .loading
        do {
            configs = try await configRepository.fetchAll()
            let standardConfigs = try await standardRepository.fetch()
            standards = standardConfigs.kept
            if let alarmId, let alarm = try await repository.fetch(alarmId) {
                name = alarm.name
                upBy = alarm.upBy
                weekdays = alarm.weekdays
                plan = alarm.plan
                ringSetup = RingSetup(alarm.rings)
                quietUntil = alarm.quietUntil
                if plan == .custom { ringSetup.rings.addUpBy() }
            } else {
                pick(standardConfigs.newAlarmPlan(among: configs))
            }
            viewState = .loaded
        } catch {
            viewState = .error(UserFacingError(
                title: isNew ? String(localized: "Couldn't Load Your Configs") : String(localized: "Couldn't Open This Alarm"),
                message: String(localized: "Dysania couldn't read what you saved. Press Cancel, then try again.")
            ))
        }
    }

    /// Custom starts from the rings that were showing, so a severity or a config
    /// can be changed a little.
    func pick(_ plan: RingPlan) {
        self.plan = plan
        switch plan {
        case let .severity(severity):
            ringSetup = RingSetup(severity.rings)
        case let .config(id):
            if let config = configs.first(where: { $0.id == id }) {
                ringSetup = RingSetup(config.rings)
            }
        case .custom:
            ringSetup.rings.addUpBy()
        }
    }

    func saveAsConfig() async {
        let name = configName.trimmingCharacters(in: .whitespacesAndNewlines)
        if let problem = configs.problem(withName: name, for: nil) {
            alertError = problem
            return
        }
        let config = RingConfig(id: UUID(), name: name, rings: ringSetup.rings.minutesBefore)
        do throws(AlarmServiceError) {
            try await service.saveConfig(config)
        } catch .notSaved {
            alertError = .configNotSaved(name: name)
            return
        } catch {
            // Quiet on purpose: the config is stored, and no alarm uses it yet.
        }
        configs.append(config)
        configs.sort { $0.name < $1.name }
        configName = ""
        pick(.config(id: config.id))
    }

    func save() async -> Bool {
        isSaving = true
        defer { isSaving = false }

        guard await requestPermission() else { return false }

        let alarm = Alarm(
            id: alarmId ?? UUID(),
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            upBy: upBy,
            weekdays: weekdays,
            plan: plan,
            rings: ringSetup.rings.minutesBefore,
            turnedOnAt: time.now(),
            // An alarm that rings once is for the next time it's that time, also when
            // "I'm Up" was pressed for today.
            quietUntil: weekdays.isEmpty ? nil : quietUntil
        )
        do throws(AlarmServiceError) {
            try await service.saveAlarm(alarm)
            return true
        } catch {
            if error != .notSaved { alarmId = alarm.id }
            alertError = message(for: error)
            return false
        }
    }

    /// Asks before saving: an alarm that can't ring isn't worth having.
    private func requestPermission() async -> Bool {
        do {
            let isAllowed = try await service.requestPermission()
            if !isAllowed { permissionError = .alarmsNotAllowed }
            return isAllowed
        } catch {
            permissionError = .couldNotAskForAlarms
            return false
        }
    }

    private func message(for error: AlarmServiceError) -> UserFacingError {
        switch error {
        case .notSaved:
            isNew
                ? UserFacingError(
                    title: String(localized: "Couldn't Add \(upBy.text)"),
                    message: String(localized: "It isn't in your list yet, so it won't ring. Try saving again.")
                )
                : UserFacingError(
                    title: String(localized: "Your Changes Weren't Saved"),
                    message: String(localized: "The alarm still rings the way it did. Try saving again.")
                )
        case .active:
            UserFacingError(
                title: String(localized: "Can't Change This Alarm Yet"),
                message: String(localized: "It started ringing while you were editing. Press Cancel, then I'm Up.")
            )
        case .tooManyRings:
            UserFacingError(
                title: String(localized: "No Room for All of These Rings"),
                message: String(localized: "iOS won't take any more alarms. Pick fewer rings, or turn off another alarm and save again.")
            )
        case .notScheduled:
            UserFacingError(
                title: String(localized: "\(upBy.text) May Not Ring"),
                message: String(localized: "It's saved, but iOS didn't take all of its rings. Try saving again.")
            )
        }
    }
}
