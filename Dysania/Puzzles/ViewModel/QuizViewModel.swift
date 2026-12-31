import Foundation
import Observation

/// What it takes to end the alarms that have started ringing.
@MainActor @Observable
final class QuizViewModel {
    enum ViewState {
        case idle
        case loading
        case loaded
        case error(UserFacingError)
    }

    enum Step: Equatable {
        case solving
        /// All solved, but the rings couldn't be stopped. Trying again doesn't mean
        /// solving again.
        case stillRinging
        case done(nextRing: Date?)
    }

    private(set) var viewState: ViewState = .idle
    private(set) var step = Step.solving
    private(set) var round: PuzzleRound?
    private(set) var left = 1
    var alertError: UserFacingError?

    private var alarms: [Alarm] = []
    private let repository: PuzzleSettingsRepository
    private let alarmRepository: AlarmRepository
    private let service: AlarmService
    private let time: TimeClient
    private let pause: (Duration) async -> Void

    init(
        repository: PuzzleSettingsRepository = .live(),
        alarmRepository: AlarmRepository = .live(),
        service: AlarmService = DependencyContainer.shared.alarms,
        time: TimeClient = .live(),
        pause: @escaping (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.repository = repository
        self.alarmRepository = alarmRepository
        self.service = service
        self.time = time
        self.pause = pause
    }

    func setup() async {
        guard case .idle = viewState else { return }
        viewState = .loading
        do {
            let morning = try await repository.openMorning(time.now())
            alarms = try await alarmRepository.fetchAll()
            left = morning.left
            round = PuzzleRound(kind: morning.kind, pause: pause) { [weak self] in await self?.solved() }
            // All solved earlier, but the rings couldn't be stopped.
            if left == 0 { step = .stillRinging }
            viewState = .loaded
        } catch {
            viewState = .error(UserFacingError(
                title: "Couldn't Open the Puzzles",
                message: "The rest of the rings will still go off. Press Not Now, then I'm Up again."
            ))
        }
    }

    /// `nil` once the last one has rung.
    func ringsLeftText(at now: Date) -> String? {
        let count = alarms.ringsLeft(at: now, calendar: time.calendar())
        return count == 0 ? nil : count == 1 ? "1 ring left" : "\(count) rings left"
    }

    private func solved() async {
        // Quiet on purpose: it only counts if the rings can't be stopped. At worst they have
        // to be solved again then.
        try? await repository.solveOne()
        await pause(.milliseconds(600))
        left -= 1
        if left > 0 {
            round?.next()
        } else {
            await stopRings()
        }
    }

    func stopRings() async {
        do throws(AlarmServiceError) {
            let nextRing = try await service.endWakeUps()
            // Quiet on purpose: the rings are off, and by tomorrow it starts over anyway.
            try? await repository.closeMorning()
            step = .done(nextRing: nextRing)
        } catch {
            step = .stillRinging
            alertError = UserFacingError(
                title: "Couldn't Stop the Other Rings",
                message: "They may still go off. You don't have to solve anything again, just press Stop the Rings."
            )
        }
    }

    func nextRingText(_ date: Date?) -> String {
        guard let date else { return "No other alarm is on." }
        let calendar = time.calendar()
        let clock = date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, calendar: calendar, timeZone: calendar.timeZone))
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: time.now()), to: calendar.startOfDay(for: date)).day ?? 0
        return switch days {
        case 0: "The next ring is at \(clock)."
        case 1: "The next ring is tomorrow at \(clock)."
        default:
            "The next ring is on \(date.formatted(Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.wide))) at \(clock)."
        }
    }
}
