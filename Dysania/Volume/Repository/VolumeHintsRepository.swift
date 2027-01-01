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
                try await local.updateSingleton(VolumeHints.self) { $0.showTip() }
            },
            closeTip: {
                try await local.updateSingleton(VolumeHints.self) { $0.closeTip() }
            },
            ask: {
                try await local.updateSingleton(VolumeHints.self) { $0.ask() }
            },
            closeQuestion: {
                try await local.updateSingleton(VolumeHints.self) { $0.closeQuestion() }
            },
            closeAll: {
                try await local.updateSingleton(VolumeHints.self) { $0.closeAll() }
            },
            hintsStream: {
                local.observeSingleton(VolumeHints.self)
            }
        )
    }
}
