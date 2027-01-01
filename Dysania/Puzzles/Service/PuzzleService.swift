import Foundation

enum PuzzleServiceError: Error {
    /// Nothing changed.
    case notSaved
    /// Nothing changed, because an alarm still has rings to go.
    case active
}

/// Changes which puzzles there are. Not while an alarm is going, or the way out would be
/// to ask for fewer. That's checked here and not only on the screen, which may have been
/// open since before the first ring.
struct PuzzleService: Sendable {
    /// Turning them on is always fine. It only makes the morning harder.
    var setOn: @Sendable (_ isOn: Bool) async throws(PuzzleServiceError) -> Void
    var add: @Sendable (_ kind: PuzzleKind) async throws(PuzzleServiceError) -> Void
    var remove: @Sendable (_ kind: PuzzleKind) async throws(PuzzleServiceError) -> Void
    var setAmount: @Sendable (_ amount: Int) async throws(PuzzleServiceError) -> Void
    /// For one kind only. With `nil` it follows the others again.
    var setOwnAmount: @Sendable (_ kind: PuzzleKind, _ amount: Int?) async throws(PuzzleServiceError) -> Void
}

extension PuzzleService {
    static func live(
        settingsRepository: PuzzleSettingsRepository = .live(),
        alarmRepository: AlarmRepository = .live(),
        time: TimeClient = .live()
    ) -> Self {
        let service = LivePuzzleService(alarmRepository: alarmRepository, time: time)
        return Self(
            setOn: { isOn async throws(PuzzleServiceError) in
                guard isOn else { return try await service.change { try await settingsRepository.setOn(false) } }
                do {
                    try await settingsRepository.setOn(true)
                } catch {
                    throw .notSaved
                }
            },
            add: { kind async throws(PuzzleServiceError) in
                try await service.change { try await settingsRepository.add(kind) }
            },
            remove: { kind async throws(PuzzleServiceError) in
                try await service.change { try await settingsRepository.remove(kind) }
            },
            setAmount: { amount async throws(PuzzleServiceError) in
                try await service.change { try await settingsRepository.setAmount(amount) }
            },
            setOwnAmount: { kind, amount async throws(PuzzleServiceError) in
                try await service.change { try await settingsRepository.setOwnAmount(kind, amount) }
            }
        )
    }
}

private actor LivePuzzleService {
    private let alarmRepository: AlarmRepository
    private let time: TimeClient

    init(alarmRepository: AlarmRepository, time: TimeClient) {
        self.alarmRepository = alarmRepository
        self.time = time
    }

    func change(_ change: @Sendable () async throws -> Void) async throws(PuzzleServiceError) {
        do {
            let alarms = try await alarmRepository.fetchAll()
            guard !alarms.contains(where: { $0.isActive(at: time.now(), calendar: time.calendar()) }) else {
                throw PuzzleServiceError.active
            }
            try await change()
        } catch let error as PuzzleServiceError {
            throw error
        } catch {
            throw .notSaved
        }
    }
}
