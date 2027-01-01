import Foundation
import Observation

/// The configs in Settings, and which of them new alarms start with.
@MainActor @Observable
final class ConfigSectionViewModel {
    enum ViewState {
        case idle
        case loading
        case loaded
        case error(UserFacingError)
    }

    private(set) var viewState: ViewState = .idle
    private var standardConfigs = StandardConfigs.defaultValue
    private(set) var configs: [RingConfig] = []
    var isPresentingConfigEditor = false
    private(set) var editingConfigId: UUID?
    /// A built-in one, which has no id.
    private(set) var editingStandard: Severity?
    var alertError: UserFacingError?

    private let configRepository: RingConfigRepository
    private let standardRepository: StandardConfigsRepository
    private let service: ConfigService
    private var configsWatcher: Task<Void, Never>?
    private var standardsWatcher: Task<Void, Never>?

    init(
        configRepository: RingConfigRepository = .live(),
        standardRepository: StandardConfigsRepository = .live(),
        service: ConfigService = DependencyContainer.shared.configs
    ) {
        self.configRepository = configRepository
        self.standardRepository = standardRepository
        self.service = service
    }

    func setup() async {
        guard case .idle = viewState else { return }
        viewState = .loading
        do {
            standardConfigs = try await standardRepository.fetch()
            configs = try await configRepository.fetchAll()
        } catch {
            viewState = .error(.settingsNotLoaded)
            return
        }
        viewState = .loaded
        startWatching()
    }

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
            try await service.delete(config.id)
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
            try await service.removeStandard(severity)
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

    // MARK: - Watching

    private func startWatching() {
        configsWatcher?.cancel()
        configsWatcher = Task { [weak self, configRepository] in
            do {
                for try await configs in await configRepository.configsStream() {
                    self?.configs = configs
                }
            } catch {
                self?.viewState = .error(.settingsNotLoaded)
            }
        }
        standardsWatcher?.cancel()
        standardsWatcher = Task { [weak self, standardRepository] in
            do {
                for try await standards in await standardRepository.standardsStream() {
                    self?.standardConfigs = standards
                }
            } catch {
                self?.viewState = .error(.settingsNotLoaded)
            }
        }
    }

    isolated deinit {
        configsWatcher?.cancel()
        standardsWatcher?.cancel()
    }
}
