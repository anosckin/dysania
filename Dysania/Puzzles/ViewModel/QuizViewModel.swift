import Foundation
import Observation

/// What it takes to end the alarms that have started ringing.
@MainActor @Observable
final class QuizViewModel {
    enum ViewState {
        case idle
        case loading
        /// With the puzzle on the screen, so it's never open without one.
        case loaded(PuzzleRound)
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
    private(set) var left = 1
    var alertError: UserFacingError?

    private var alarms: [Alarm] = []
    private var kind: PuzzleKind?
    private var voiceOverTask: Task<Void, Never>?
    private let repository: PuzzleSettingsRepository
    private let alarmRepository: AlarmRepository
    private let service: AlarmService
    private let voiceOver: VoiceOverClient
    private let time: TimeClient
    private let pause: (Duration) async -> Void

    init(
        repository: PuzzleSettingsRepository = .live(),
        alarmRepository: AlarmRepository = .live(),
        service: AlarmService = DependencyContainer.shared.alarms,
        voiceOver: VoiceOverClient = .live(),
        time: TimeClient = .live(),
        pause: @escaping (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.repository = repository
        self.alarmRepository = alarmRepository
        self.service = service
        self.voiceOver = voiceOver
        self.time = time
        self.pause = pause
    }

    func setup() async {
        guard case .idle = viewState else { return }
        viewState = .loading
        followVoiceOver()
        await open()
    }

    private func open() async {
        do {
            let morning = await voiceOver.isOn()
                ? try await repository.openMorningWithVoiceOver(time.now())
                : try await repository.openMorning(time.now())
            alarms = try await alarmRepository.fetchAll()
            kind = morning.kind
            left = morning.left
            // All solved earlier, but the rings couldn't be stopped.
            if left == 0 { step = .stillRinging }
            viewState = .loaded(PuzzleRound(kind: morning.kind, pause: pause) { [weak self] in await self?.solved() })
        } catch {
            viewState = .error(UserFacingError(
                title: String(localized: "Couldn't Open the Puzzles"),
                message: String(localized: "The rest of the rings will still go off. Press Not Now, then I'm Up again.")
            ))
        }
    }

    var round: PuzzleRound? {
        if case let .loaded(round) = viewState { round } else { nil }
    }

    /// Turned on while the puzzle is there. One that can't be solved without seeing it makes
    /// room for one that can. The others stay, and so does what's solved.
    private func followVoiceOver() {
        let changes = voiceOver.changes()
        voiceOverTask = Task { [weak self] in
            for await isOn in changes {
                guard let self else { return }
                if isOn, step == .solving, kind?.worksWithVoiceOver == false { await open() }
            }
        }
    }

    /// `nil` once the last one has rung.
    func ringsLeftText(at now: Date) -> String? {
        let count = alarms.ringsLeft(at: now, calendar: time.calendar())
        return count == 0 ? nil : count == 1 ? String(localized: "1 ring left") : String(localized: "\(count) rings left")
    }

    private func solved() async {
        // Quiet on purpose: it only counts if the rings can't be stopped. At worst they have
        // to be solved again then.
        try? await repository.solveOne()
        let solved = round
        await pause(.milliseconds(600))
        // VoiceOver was turned on just now, and there's another puzzle.
        guard round === solved else { return }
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
                title: String(localized: "Couldn't Stop the Other Rings"),
                message: String(localized: "They may still go off. You don't have to solve anything again, just press Stop the Rings.")
            )
        }
    }

    func nextRingText(_ date: Date?) -> String {
        guard let date else { return String(localized: "No other alarm is on.") }
        let calendar = time.calendar()
        let clock = date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, calendar: calendar, timeZone: calendar.timeZone))
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: time.now()), to: calendar.startOfDay(for: date)).day ?? 0
        let day = date.formatted(Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.wide))
        return switch days {
        case 0: String(localized: "The next ring is at \(clock).")
        case 1: String(localized: "The next ring is tomorrow at \(clock).")
        default: String(localized: "The next ring is on \(day) at \(clock).")
        }
    }

    isolated deinit {
        voiceOverTask?.cancel()
    }
}
