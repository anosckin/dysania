import Foundation
import Observation

@MainActor @Observable
final class ProblemsViewModel {
    enum ViewState {
        case idle
        case loading
        case loaded
        case error(UserFacingError)
    }

    private(set) var viewState: ViewState = .idle
    /// `nil` once all are solved but the rings couldn't be stopped, so trying
    /// again doesn't mean solving them again.
    private(set) var problem: LinearProblem? = .random()
    private(set) var number = 1
    private(set) var count = 1
    private(set) var isWrong = false
    var answer = ""
    var alertError: UserFacingError?

    private let alarmId: UUID
    private let repository: AlarmRepositoryProtocol
    private let service: AlarmServiceProtocol

    init(
        alarmId: UUID,
        repository: AlarmRepositoryProtocol = AlarmRepository(),
        service: AlarmServiceProtocol = DependencyContainer.shared.alarms
    ) {
        self.alarmId = alarmId
        self.repository = repository
        self.service = service
    }

    var canCheck: Bool {
        x != nil
    }

    private var x: Int? {
        // Quiet on purpose: Check stays off until a number is typed. The format
        // also reads digits that aren't 0 to 9, which some keyboards type.
        try? Int(answer, format: .number)
    }

    func setup() async {
        guard case .idle = viewState else { return }
        viewState = .loading
        do {
            if let alarm = try await repository.fetch(id: alarmId) {
                count = alarm.problemCount
            }
            viewState = .loaded
        } catch {
            viewState = .error(UserFacingError(
                title: "Couldn't Open This Alarm",
                message: "The rest of its rings will still go off. Press Cancel, then I'm Up again."
            ))
        }
    }

    /// `true` when that was the last one and the rings are stopped.
    func check() async -> Bool {
        guard let problem, let x else { return false }
        answer = ""
        isWrong = x != problem.x
        // A new one after a wrong answer too, so it can't be guessed.
        guard !isWrong else {
            self.problem = .random()
            return false
        }
        guard number == count else {
            number += 1
            self.problem = .random()
            return false
        }
        if await stopRings() { return true }
        self.problem = nil
        return false
    }

    func stopRings() async -> Bool {
        do throws(AlarmServiceError) {
            try await service.markUp(id: alarmId)
            return true
        } catch {
            alertError = UserFacingError(
                title: "Couldn't Stop the Other Rings",
                message: "They may still go off. You don't have to solve anything again, just press Stop the Rings."
            )
            return false
        }
    }
}
