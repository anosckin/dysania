import Foundation

protocol VolumeHintsRepositoryProtocol: Sendable {
    /// Does nothing if it has been shown before.
    func showTip() async throws
    func closeTip() async throws
    /// Does nothing if it has been asked before.
    func ask() async throws
    func closeQuestion() async throws
    func closeAll() async throws
    func hintsStream() async -> AsyncThrowingStream<VolumeHints, Error>
}

struct VolumeHintsRepository: VolumeHintsRepositoryProtocol {
    private let local: LocalDataSourceProtocol

    init(local: LocalDataSourceProtocol = DataSourceContainer.shared.local) {
        self.local = local
    }

    func showTip() async throws {
        try await local.updateSingleton(VolumeHints.self) { hints in
            if hints.tip == .waiting { hints.tip = .showing }
        }
    }

    func closeTip() async throws {
        try await local.updateSingleton(VolumeHints.self) { $0.tip = .done }
    }

    /// Takes the tip's place, so the two are never on screen together.
    func ask() async throws {
        try await local.updateSingleton(VolumeHints.self) { hints in
            guard hints.question == .waiting else { return }
            hints.question = .showing
            hints.tip = .done
        }
    }

    func closeQuestion() async throws {
        try await local.updateSingleton(VolumeHints.self) { $0.question = .done }
    }

    func closeAll() async throws {
        try await local.updateSingleton(VolumeHints.self) { hints in
            if hints.tip == .showing { hints.tip = .done }
            if hints.question == .showing { hints.question = .done }
        }
    }

    func hintsStream() async -> AsyncThrowingStream<VolumeHints, Error> {
        await local.observeSingleton(VolumeHints.self)
    }
}
