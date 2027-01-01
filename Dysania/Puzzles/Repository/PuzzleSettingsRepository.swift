import Foundation

struct PuzzleSettingsRepository: Sendable {
    var fetch: @Sendable () async throws -> PuzzleSettings
    var setOn: @Sendable (_ isOn: Bool) async throws -> Void
    /// What there is to solve. The same kind when it's opened again, until it's closed, but
    /// from the start.
    var openMorning: @Sendable (_ now: Date) async throws -> PuzzleMorning
    /// The same, but only with kinds that can be solved without seeing them.
    var openMorningWithVoiceOver: @Sendable (_ now: Date) async throws -> PuzzleMorning
    var solveOne: @Sendable () async throws -> Void
    var closeMorning: @Sendable () async throws -> Void
    var add: @Sendable (_ kind: PuzzleKind) async throws -> Void
    /// Does nothing when it's the only one.
    var remove: @Sendable (_ kind: PuzzleKind) async throws -> Void
    var setAmount: @Sendable (_ amount: Int) async throws -> Void
    /// For one kind only. With `nil` it follows the others again.
    var setOwnAmount: @Sendable (_ kind: PuzzleKind, _ amount: Int?) async throws -> Void
    var settingsStream: @Sendable () async -> AsyncThrowingStream<PuzzleSettings, Error>
}

extension PuzzleSettingsRepository {
    static func live(local: LocalDataSource = DataSourceContainer.shared.local) -> Self {
        Self(
            fetch: {
                try await local.fetchSingleton(PuzzleSettings.self)
            },
            setOn: { isOn in
                try await local.updateSingleton(PuzzleSettings.self) { $0.setOn(isOn) }
            },
            openMorning: { now in
                var settings = try await local.updateSingleton(PuzzleSettings.self) { _ = $0.open(at: now) }
                // It has just been opened, so this only reads what's left.
                return settings.open(at: now)
            },
            openMorningWithVoiceOver: { now in
                var settings = try await local.updateSingleton(PuzzleSettings.self) { _ = $0.open(at: now, isVoiceOverOn: true) }
                return settings.open(at: now, isVoiceOverOn: true)
            },
            solveOne: {
                try await local.updateSingleton(PuzzleSettings.self) { $0.solveOne() }
            },
            closeMorning: {
                try await local.updateSingleton(PuzzleSettings.self) { $0.closeMorning() }
            },
            add: { kind in
                try await local.updateSingleton(PuzzleSettings.self) { $0.add(kind) }
            },
            remove: { kind in
                try await local.updateSingleton(PuzzleSettings.self) { $0.remove(kind) }
            },
            setAmount: { amount in
                try await local.updateSingleton(PuzzleSettings.self) { $0.setAmount(amount) }
            },
            setOwnAmount: { kind, amount in
                try await local.updateSingleton(PuzzleSettings.self) { $0.setOwnAmount(kind, amount) }
            },
            settingsStream: {
                local.observeSingleton(PuzzleSettings.self)
            }
        )
    }
}
