import Foundation
import Observation

@MainActor @Observable
final class ConfigListViewModel {
    enum ViewState {
        case idle
        case loading
        case loaded
        case error(UserFacingError)
    }

    private(set) var viewState: ViewState = .idle
    private(set) var configs: [RingConfig] = []
    var isPresentingEditor = false
    private(set) var editingConfigId: UUID?
    var alertError: UserFacingError?

    private static let loadError = UserFacingError(
        title: "Couldn't Load Your Configs",
        message: "Dysania couldn't read them. Your alarms still ring. Close the app and open it again."
    )

    private let repository: RingConfigRepositoryProtocol
    private let service: AlarmServiceProtocol
    private var watcherTask: Task<Void, Never>?

    init(
        repository: RingConfigRepositoryProtocol = RingConfigRepository(),
        service: AlarmServiceProtocol = DependencyContainer.shared.alarms
    ) {
        self.repository = repository
        self.service = service
    }

    func setup() async {
        guard case .idle = viewState else { return }
        viewState = .loading
        do {
            configs = try await repository.fetchAll()
            viewState = .loaded
            startWatching()
        } catch {
            viewState = .error(Self.loadError)
        }
    }

    func presentNewConfig() {
        editingConfigId = nil
        isPresentingEditor = true
    }

    func presentEdit(id: UUID) {
        editingConfigId = id
        isPresentingEditor = true
    }

    func delete(_ config: RingConfig) {
        Task {
            do throws(AlarmServiceError) {
                try await service.deleteConfig(id: config.id)
            } catch .notSaved {
                alertError = UserFacingError(
                    title: "Couldn't Delete \(config.name)",
                    message: "It's still in your list. Try deleting it again."
                )
            } catch .active {
                alertError = .configIsActive(name: config.name)
            } catch {
                // Quiet on purpose: the config is gone, and the alarms that used
                // it keep the same rings.
            }
        }
    }

    private func startWatching() {
        watcherTask?.cancel()
        watcherTask = Task { [weak self, repository] in
            do {
                for try await configs in await repository.configsStream() {
                    self?.configs = configs
                }
            } catch {
                self?.viewState = .error(Self.loadError)
            }
        }
    }

    isolated deinit {
        watcherTask?.cancel()
    }
}
