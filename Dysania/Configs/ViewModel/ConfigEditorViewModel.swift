import Foundation
import Observation

@MainActor @Observable
final class ConfigEditorViewModel {
    enum ViewState {
        case idle
        case loading
        case loaded
        case error(UserFacingError)
    }

    private(set) var viewState: ViewState = .idle
    private var isSaving = false

    var name = ""
    var ringSetup = RingSetup(Severity.standard.rings)
    var alertError: UserFacingError?
    /// New alarms start with this one. Stored with Save, like the rest.
    var isForNewAlarms = false
    private var wasForNewAlarms = false
    /// How many alarms a change here changes too.
    private(set) var alarmCount = 0

    /// `nil` while the config is new.
    private var configId: UUID?
    /// A built-in one that's being changed. Saving makes it a config like any other.
    private var builtIn: Severity?
    /// Decided once, so saving again after iOS didn't take the rings doesn't add a second one.
    private let newId = UUID()
    private var configs: [RingConfig] = []
    private let repository: RingConfigRepository
    private let alarmRepository: AlarmRepository
    private let standardRepository: StandardConfigsRepository
    private let service: AlarmService

    init(
        configId: UUID?,
        builtIn: Severity? = nil,
        repository: RingConfigRepository = .live(),
        alarmRepository: AlarmRepository = .live(),
        standardRepository: StandardConfigsRepository = .live(),
        service: AlarmService = DependencyContainer.shared.alarms
    ) {
        self.configId = configId
        self.builtIn = builtIn
        self.repository = repository
        self.alarmRepository = alarmRepository
        self.standardRepository = standardRepository
        self.service = service
    }

    var title: String {
configId == nil && builtIn == nil ? String(localized: "Add Config") : String(localized: "Edit Config")
    }

    var canSave: Bool {
        guard case .loaded = viewState else { return false }
        return !ringSetup.rings.isEmpty && !trimmedName.isEmpty && !isSaving
    }

    /// `nil` when no alarm uses it.
    var usedByText: String? {
        switch alarmCount {
        case 0: nil
        case 1: String(localized: "Used by 1 alarm")
        default: String(localized: "Used by \(alarmCount) alarms")
        }
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func setup() async {
        guard case .idle = viewState else { return }
        viewState = .loading
        do {
            configs = try await repository.fetchAll()
            let newAlarmPlan = try await standardRepository.fetch().newAlarmPlan(among: configs)
            if let config = configs.first(where: { $0.id == configId }) {
                name = config.name
                ringSetup = RingSetup(config.rings)
                alarmCount = try await alarmRepository.fetchAllUsingConfig(config.id).count
                isForNewAlarms = newAlarmPlan == .config(id: config.id)
            } else if let builtIn {
                name = builtIn.name
                ringSetup = RingSetup(builtIn.rings)
                alarmCount = try await alarmRepository.fetchAll().count { $0.plan == .severity(builtIn) }
                isForNewAlarms = newAlarmPlan == .severity(builtIn)
            }
            wasForNewAlarms = isForNewAlarms
            ringSetup.rings.addUpBy()
            viewState = .loaded
        } catch {
            viewState = .error(UserFacingError(
                title: String(localized: "Couldn't Load Your Configs"),
                message: String(localized: "Dysania couldn't read what you saved. Press Cancel, then try again.")
            ))
        }
    }

    func save() async -> Bool {
        isSaving = true
        defer { isSaving = false }

        if let problem = configs.problem(withName: trimmedName, for: configId) {
            alertError = problem
            return false
        }
        let config = RingConfig(id: configId ?? newId, name: trimmedName, rings: ringSetup.rings.minutesBefore)
        do throws(AlarmServiceError) {
            if let builtIn {
                try await service.replaceStandardConfig(builtIn, config)
            } else {
                try await service.saveConfig(config)
            }
            return await saveNewAlarms(config)
        } catch {
            let isStored = error == .tooManyRings || error == .notScheduled
            // Quiet on purpose: a new config is stored, and no alarm uses it yet. Saving it
            // again would add a second one.
            if configId == nil, builtIn == nil, isStored { return await saveNewAlarms(config) }
            if isStored {
                // It's a config of its own now, and saving again changes that one.
                configId = config.id
                builtIn = nil
            }
            alertError = switch error {
            case .notSaved:
                .configNotSaved(name: config.name)
            case .active:
                .configIsActive(name: config.name)
            case .tooManyRings:
                UserFacingError(
                    title: String(localized: "No Room for All of These Rings"),
                    message: String(localized: "\(config.name) is saved, but iOS won't take more alarms for the ones that use it. Pick fewer rings and save again.")
                )
            case .notScheduled:
                UserFacingError(
                    title: String(localized: "Alarms Using \(config.name) May Not Ring"),
                    message: String(localized: "It's saved, but iOS didn't take all the new rings. Try saving again.")
                )
            }
            return false
        }
    }

    /// After the config, which has to be there first. A built-in one that was changed
    /// is followed by itself.
    private func saveNewAlarms(_ config: RingConfig) async -> Bool {
        guard isForNewAlarms != wasForNewAlarms else { return true }
        do {
            try await standardRepository.setNewAlarmPlan(isForNewAlarms ? .config(id: config.id) : .severity(.standard))
            wasForNewAlarms = isForNewAlarms
            return true
        } catch {
            // The config is stored, so saving again changes that one.
            configId = config.id
            builtIn = nil
            alertError = UserFacingError(
                title: String(localized: "Couldn't Change New Alarms"),
                message: isForNewAlarms
                    ? String(localized: "\(config.name) is saved, but new alarms don't start with it yet. Try saving again.")
                    : String(localized: "\(config.name) is saved, but new alarms still start with it. Try saving again.")
            )
            return false
        }
    }
}
