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
    var draftRings = [DraftRing](Severity.moderate.rings)
    var ringMode: RingMode = .minutes
    /// Only for setting rings as times. A config has no time of its own.
    var exampleUpBy = ClockTime(hour: 7, minute: 0)
    var alertError: UserFacingError?

    /// `nil` while the config is new.
    private let configId: UUID?
    private var configs: [RingConfig] = []
    private let repository: RingConfigRepositoryProtocol
    private let service: AlarmServiceProtocol

    init(
        configId: UUID?,
        repository: RingConfigRepositoryProtocol = RingConfigRepository(),
        service: AlarmServiceProtocol = DependencyContainer.shared.alarms
    ) {
        self.configId = configId
        self.repository = repository
        self.service = service
    }

    var title: String {
        configId == nil ? "Add Config" : "Edit Config"
    }

    var canSave: Bool {
        guard case .loaded = viewState else { return false }
        return !draftRings.isEmpty && !trimmedName.isEmpty && !isSaving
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
                draftRings = [DraftRing](config.rings)
                if config.rings.contains(where: { $0 > RingMode.minutes.limit }) { ringMode = .times }
            }
            viewState = .loaded
        } catch {
            viewState = .error(UserFacingError(
                title: "Couldn't Load Your Configs",
                message: "Dysania couldn't read what you saved. Press Cancel, then try again."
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
        let config = RingConfig(id: configId ?? UUID(), name: trimmedName, rings: draftRings.rings)
        do throws(AlarmServiceError) {
            try await service.save(config)
            return true
        } catch {
            alertError = switch error {
            case .notSaved:
                .configNotSaved(name: config.name)
            case .active:
                .configIsActive(name: config.name)
            case .tooManyRings:
                UserFacingError(
                    title: "No Room for All of These Rings",
                    message: "\(config.name) is saved, but iOS won't take more alarms for the ones that use it. Pick fewer rings and save again."
                )
            case .notScheduled:
                UserFacingError(
                    title: "Alarms Using \(config.name) May Not Ring",
                    message: "It's saved, but iOS didn't take all the new rings. Try saving again."
                )
            }
            return false
        }
    }
}
