import Foundation
import Observation

@MainActor @Observable
final class RootViewModel {
    let router = Router()
    var alertError: UserFacingError?
    var isPresentingProblems = false
    var isPresentingVolumeHelp = false
    private(set) var isAskingAboutVolume = false
    private(set) var problemsAlarmId: UUID?
    private var alarms: [Alarm] = []

    private let repository: AlarmRepository
    private let hintsRepository: VolumeHintsRepository
    private let service: AlarmService
    private let time: TimeClient

    init(
        repository: AlarmRepository = .live(),
        hintsRepository: VolumeHintsRepository = .live(),
        service: AlarmService = DependencyContainer.shared.alarms,
        time: TimeClient = .live()
    ) {
        self.repository = repository
        self.hintsRepository = hintsRepository
        self.service = service
        self.time = time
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
            guard !isPresentingProblems else { continue }
            // Another alarm can ring sooner without having started yet.
            if let wakeUp = wakeUps(at: time.now()).first(where: \.hasRung) {
                presentProblems(for: wakeUp)
            } else {
                // That was the last ring, so there's nothing to solve.
                await askAboutVolume()
            }
        }
    }

    private func presentProblems(for wakeUp: WakeUp) {
        problemsAlarmId = wakeUp.alarmId
        isPresentingProblems = true
    }

    /// The one to be up by first, when there are more.
    func wakeUp(at now: Date) -> WakeUp? {
        wakeUps(at: now).first
    }

    private func wakeUps(at now: Date) -> [WakeUp] {
        let calendar = time.calendar()
        return alarms.compactMap { $0.wakeUp(at: now, calendar: calendar) }.sorted { $0.ringsLeft[0] < $1.ringsLeft[0] }
    }

    /// One tap is enough for waking up early. Once it has rung, it takes more.
    func markUp(_ wakeUp: WakeUp) async {
        guard !wakeUp.hasRung else {
            presentProblems(for: wakeUp)
            return
        }
        do throws(AlarmServiceError) {
            try await service.markUp(wakeUp.alarmId)
        } catch {
            alertError = UserFacingError(
                title: "Couldn't Stop the Other Rings",
                message: "The rest of the rings before \(wakeUp.upBy.text) may still go off. Press I'm Up again."
            )
        }
    }

    // MARK: - Alarm volume

    func followVolumeHints() async {
        do {
            for try await hints in await hintsRepository.hintsStream() {
                isAskingAboutVolume = hints.question == .showing
            }
        } catch {
            // Not worth an error: the alarms work without the question.
            isAskingAboutVolume = false
        }
    }

    /// Only once the rings are over, so it's never in the way of stopping them.
    func askAboutVolume() async {
        // Quiet on purpose: nobody is waiting for this question.
        try? await hintsRepository.ask()
    }

    func answerTooQuiet() async {
        isPresentingVolumeHelp = true
        // Quiet on purpose: the steps are open, and that's what the answer is for.
        try? await hintsRepository.closeQuestion()
    }

    func answerLoudEnough() async {
        do {
            try await hintsRepository.closeQuestion()
        } catch {
            alertError = UserFacingError(
                title: "Couldn't Save Your Answer",
                message: "Dysania still asks if your alarm was loud enough. Press Loud Enough again."
            )
        }
    }

    /// Ignoring them is an answer too. They don't come back.
    func appWentToBackground() async {
        // Quiet on purpose: the worst that happens is seeing one of them again.
        try? await hintsRepository.closeAll()
    }

    // MARK: - Opening the app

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
