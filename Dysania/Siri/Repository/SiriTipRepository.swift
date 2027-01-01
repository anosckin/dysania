import Foundation

struct SiriTipRepository: Sendable {
    var fetch: @Sendable () async throws -> SiriTip
    var close: @Sendable (_ date: Date) async throws -> Void
    var markUsed: @Sendable () async throws -> Void
    /// For the debug screen.
    var set: @Sendable (_ tip: SiriTip) async throws -> Void
    var tipStream: @Sendable () async -> AsyncThrowingStream<SiriTip, Error>
}

extension SiriTipRepository {
    static func live(local: LocalDataSource = DataSourceContainer.shared.local) -> Self {
        Self(
            fetch: {
                try await local.fetchSingleton(SiriTip.self)
            },
            close: { date in
                try await local.updateSingleton(SiriTip.self) { $0.closedAt = date }
            },
            markUsed: {
                try await local.updateSingleton(SiriTip.self) { $0.wasUsed = true }
            },
            set: { tip in
                try await local.updateSingleton(SiriTip.self) { $0 = tip }
            },
            tipStream: {
                local.observeSingleton(SiriTip.self)
            }
        )
    }
}
