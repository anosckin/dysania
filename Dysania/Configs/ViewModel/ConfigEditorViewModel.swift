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
    /// How many alarms a change here changes too.
    private(set) var alarmCount = 0

    /// `nil` while the config is new.
    private let configId: UUID?
    private var configs: [RingConfig] = []
    private let repository: RingConfigRepository
    private let alarmRepository: AlarmRepository
    private let service: AlarmService

    init(
        configId: UUID?,
        repository: RingConfigRepository = .live(),
        alarmRepository: AlarmRepository = .live(),
        service: AlarmService = DependencyContainer.shared.alarms
    ) {
        self.configId = configId
        self.repository = repository
        self.alarmRepository = alarmRepository
        self.service = service
    }

    var title: String {
        configId == nil ? String(localized: "Add Config") : String(localized: "Edit Config")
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
            if let config = configs.first(where: { $0.id == configId }) {
                name = config.name
                ringSetup = RingSetup(config.rings)
                alarmCount = try await alarmRepository.fetchAllUsingConfig(config.id).count
            }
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
        let config = RingConfig(id: configId ?? UUID(), name: trimmedName, rings: ringSetup.rings.minutesBefore)
        do throws(AlarmServiceError) {
            try await service.saveConfig(config)
            return true
        } catch {
            // Quiet on purpose: a new config is stored, and no alarm uses it yet. Saving it
            // again would add a second one.
            if configId == nil, error == .tooManyRings || error == .notScheduled { return true }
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
}
