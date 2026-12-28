import Foundation

struct VolumeHintsRepository: Sendable {
    /// Does nothing if it has been shown before.
    var showTip: @Sendable () async throws -> Void
    var closeTip: @Sendable () async throws -> Void
    /// Does nothing if it has been asked before. Takes the tip's place, so the
    /// two are never on screen together.
    var ask: @Sendable () async throws -> Void
    var closeQuestion: @Sendable () async throws -> Void
    var closeAll: @Sendable () async throws -> Void
    var hintsStream: @Sendable () async -> AsyncThrowingStream<VolumeHints, Error>
}

extension VolumeHintsRepository {
    static func live(local: LocalDataSource = DataSourceContainer.shared.local) -> Self {
        Self(
            showTip: {
                try await local.updateSingleton(VolumeHints.self) { hints in
                    if hints.tip == .waiting { hints.tip = .showing }
                }
            },
            closeTip: {
                try await local.updateSingleton(VolumeHints.self) { $0.tip = .done }
            },
            ask: {
                try await local.updateSingleton(VolumeHints.self) { hints in
                    guard hints.question == .waiting else { return }
                    hints.question = .showing
                    hints.tip = .done
                }
            },
            closeQuestion: {
                try await local.updateSingleton(VolumeHints.self) { $0.question = .done }
            },
            closeAll: {
                try await local.updateSingleton(VolumeHints.self) { hints in
                    if hints.tip == .showing { hints.tip = .done }
                    if hints.question == .showing { hints.question = .done }
                }
            },
            hintsStream: {
                local.observeSingleton(VolumeHints.self)
            }
        )
    }
}
