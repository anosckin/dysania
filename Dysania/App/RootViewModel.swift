import Foundation
import Observation

@MainActor @Observable
final class RootViewModel {
    let router = Router()
    var alertError: UserFacingError?
    var isPresentingProblems = false
    private(set) var problemsAlarmId: UUID?
    private var alarms: [Alarm] = []

    private let repository: AlarmRepositoryProtocol
    private let service: AlarmServiceProtocol

    init(
        repository: AlarmRepositoryProtocol = AlarmRepository(),
        service: AlarmServiceProtocol = DependencyContainer.shared.alarms
    ) {
        self.repository = repository
        self.service = service
    }

    func followAlarms() async {
        do {
            for try await alarms in await repository.alarmsStream() {
                self.alarms = alarms
            }
        } catch {
            // The alarms can't be read. The alarm list says so.
        }
    }

    /// "I'm Up" was pressed on the alarm itself, so it doesn't have to be pressed
    /// again here.
    func followRingAnswers() async {
        for await _ in await service.ringAnswers() {
            do {
                // The app may have only just opened, with nothing loaded yet.
                alarms = try await repository.fetchAll()
            } catch {
                // The alarms can't be read. The alarm list says so.
                continue
            }
            // Not while some are being solved, so they don't start over.
            guard !isPresentingProblems, let wakeUp = wakeUp(at: .now), wakeUp.hasRung else { continue }
            presentProblems(for: wakeUp)
        }
    }

    private func presentProblems(for wakeUp: WakeUp) {
        problemsAlarmId = wakeUp.alarmId
        isPresentingProblems = true
    }

    /// The one to be up by first, when there are more.
    func wakeUp(at now: Date) -> WakeUp? {
        alarms.compactMap { $0.wakeUp(at: now) }.min { $0.ringsLeft[0] < $1.ringsLeft[0] }
    }

    /// One tap is enough for waking up early. Once it has rung, it takes more.
    func markUp(_ wakeUp: WakeUp) async {
        guard !wakeUp.hasRung else {
            presentProblems(for: wakeUp)
            return
        }
        do throws(AlarmServiceError) {
            try await service.markUp(id: wakeUp.alarmId)
        } catch {
            alertError = UserFacingError(
                title: "Couldn't Stop the Other Rings",
                message: "The rest of the rings before \(wakeUp.upBy.text) may still go off. Press I'm Up again."
            )
        }
    }

    /// iOS may have been told to allow alarms in the meantime, or the quiet
    /// after "I'm Up" is over.
    func appBecameActive() async {
        do throws(AlarmServiceError) {
            try await service.sync()
        } catch {
            alertError = switch error {
            case .tooManyRings:
                UserFacingError(
                    title: "Some Rings Won't Go Off",
                    message: "iOS won't take any more alarms. Turn off or delete one you don't need."
                )
            case .notSaved, .active, .notScheduled:
                UserFacingError(
                    title: "Couldn't Check Your Alarms",
                    message: "Some may not ring, or ring when they shouldn't. Close Dysania and open it again."
                )
            }
        }
    }
}
