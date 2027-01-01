import Foundation
import Observation

/// Solving one puzzle to see what it's like. For one that isn't in the list yet, that's
/// also how it gets there, so nobody meets it for the first time half asleep.
@MainActor @Observable
final class PuzzleTrialViewModel {
    enum Step: Equatable {
        case solving
        /// Solved, but it couldn't be added. Trying again doesn't mean solving again.
        case notAdded
        case done
    }

    let kind: PuzzleKind
    let isMine: Bool
    private(set) var step = Step.solving
    let round: PuzzleRound
    var alertError: UserFacingError?

    private let service: PuzzleService
    private let pause: (Duration) async -> Void

    init(
        kind: PuzzleKind,
        isMine: Bool,
        service: PuzzleService = DependencyContainer.shared.puzzles,
        pause: @escaping (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.kind = kind
        self.isMine = isMine
        self.service = service
        self.pause = pause
        // The round is made before there's a `self` to call back, so what it calls is filled in after.
        var onSolved: (() async -> Void)?
        round = PuzzleRound(kind: kind, pause: pause) { await onSolved?() }
        onSolved = { [weak self] in await self?.solved() }
    }

    private func solved() async {
        await pause(.milliseconds(600))
        if isMine {
            step = .done
        } else {
            await add()
        }
    }

    func add() async {
        do throws(PuzzleServiceError) {
            try await service.add(kind)
            step = .done
        } catch {
            step = .notAdded
            alertError = switch error {
            case .active: .puzzlesAreLocked
            case .notSaved: UserFacingError(
                    title: String(localized: "Couldn't Add \(kind.name)"),
                    message: String(localized: "You don't have to solve it again, just press Add \(kind.name).")
                )
            }
        }
    }
}
