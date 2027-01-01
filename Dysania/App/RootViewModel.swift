import Foundation
import Observation

@MainActor @Observable
final class RootViewModel {
    enum Tab {
        case alarms
        case settings
    }

    var selectedTab = Tab.alarms
    var alertError: UserFacingError?
    private(set) var isPresentingQuiz = false
    /// Goes up every time, so a quiz never carries on with the screen of the last one.
    private(set) var quizNumber = 1
    private var isQuizOver = false
    private var quizOpenedAt = Date.distantPast
    var isPresentingVolumeHelp = false
    private(set) var isAskingAboutVolume = false
    /// The question about it is showing.
    var ringUpdate: RingUpdate?
    private var alarms: [Alarm] = []

    private let repository: AlarmRepository
    private let hintsRepository: VolumeHintsRepository
    private let puzzleRepository: PuzzleSettingsRepository
    private let service: AlarmService
    private let time: TimeClient

    init(
        repository: AlarmRepository = .live(),
        hintsRepository: VolumeHintsRepository = .live(),
        puzzleRepository: PuzzleSettingsRepository = .live(),
        service: AlarmService = DependencyContainer.shared.alarms,
        time: TimeClient = .live()
    ) {
        self.repository = repository
        self.hintsRepository = hintsRepository
        self.puzzleRepository = puzzleRepository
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
            // Not while one is being solved, so it doesn't start over. Solving it ends
            // this alarm too.
            guard !isPresentingQuiz || isQuizOver || isQuizOld else { continue }
            // Another alarm can ring sooner without having started yet.
            if wakeUps(at: time.now()).contains(where: \.hasRung) {
                await endRings()
            } else {
                // That was the last ring, so there's nothing to solve.
                await askAboutVolume()
            }
        }
    }

    /// Through the puzzles, or straight away when they're off.
    private func endRings() async {
        guard await arePuzzlesOff() else {
            presentQuiz()
            return
        }
        do throws(AlarmServiceError) {
            _ = try await service.endWakeUps()
            await askAboutVolume()
        } catch {
            alertError = UserFacingError(
                title: String(localized: "Couldn't Stop the Other Rings"),
                message: String(localized: "They may still go off. Press I'm Up again.")
            )
        }
    }

    private func arePuzzlesOff() async -> Bool {
        do {
            return try await !puzzleRepository.fetch().isOn
        } catch {
            // Can't tell, so it goes to the puzzles. They say what's wrong and leave the rings on.
            return false
        }
    }

    private func presentQuiz() {
        // The last one may still be there, saying that the rings are off, or fading out.
        quizNumber += 1
        isQuizOver = false
        quizOpenedAt = time.now()
        isPresentingQuiz = true
        // They'd come back once it's closed.
        isPresentingVolumeHelp = false
        alertError = nil
    }

    /// From another day, when it was left open without solving it.
    private var isQuizOld: Bool {
        !PuzzleSettings.isSameMorning(quizOpenedAt, time.now())
    }

    /// The puzzles are solved and the rings are off. The screen that says so stays.
    func quizEnded() {
        isQuizOver = true
    }

    /// "Not Now", or "Done" at the end.
    func closeQuiz() async {
        isPresentingQuiz = false
        // Not before, because the quiz covers it.
        if isQuizOver { await askAboutVolume() }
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
            await endRings()
            return
        }
        do throws(AlarmServiceError) {
            try await service.markUp(wakeUp.alarmId)
        } catch {
            alertError = UserFacingError(
                title: String(localized: "Couldn't Stop the Other Rings"),
                message: String(localized: "The rest of the rings before \(wakeUp.upBy.text) may still go off. Press I'm Up again.")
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
                title: String(localized: "Couldn't Save Your Answer"),
                message: String(localized: "Dysania still asks if your alarm was loud enough. Press Loud Enough again.")
            )
        }
    }

    func appWentToBackground() async {
        guard !isPresentingQuiz else {
            // Like "Not Now", also when the screen locks by itself. Otherwise it would go on
            // where it was after some more sleep.
            if !isQuizOver { isPresentingQuiz = false }
            // Nobody can ignore the hints while the quiz covers them.
            return
        }
        // Ignoring them is an answer too. They don't come back.
        // Quiet on purpose: the worst that happens is seeing one of them again.
        try? await hintsRepository.closeAll()
    }

    // MARK: - Opening the app

    /// iOS may have been told to allow alarms in the meantime, or the quiet
    /// after "I'm Up" is over.
    func appBecameActive() async {
        if isPresentingQuiz, isQuizOld { await closeQuiz() }
        do throws(AlarmServiceError) {
            try await service.sync()
        } catch {
            alertError = Self.syncProblem(error)
            return
        }
        await askAboutRingUpdates()
    }

    private static func syncProblem(_ error: AlarmServiceError) -> UserFacingError {
        switch error {
        case .tooManyRings:
            UserFacingError(
                title: String(localized: "Some Rings Won't Go Off"),
                message: String(localized: "iOS won't take any more alarms. Turn off or delete one you don't need.")
            )
        case .notSaved, .active, .notScheduled:
            UserFacingError(
                title: String(localized: "Couldn't Check Your Alarms"),
                message: String(localized: "Some may not ring, or ring when they shouldn't. Close Dysania and open it again.")
            )
        }
    }

    // MARK: - Configs that changed somewhere else

    /// One at a time, when there are more.
    private func askAboutRingUpdates() async {
        guard !isPresentingQuiz else { return }
        do {
            ringUpdate = try await service.ringUpdates().first
        } catch {
            // Quiet on purpose: the alarms ring the way they did, and the alarm list says
            // when they can't be read.
            ringUpdate = nil
        }
    }

    func takeRingUpdate(_ update: RingUpdate) async {
        await answer(update) { () async throws(AlarmServiceError) in try await self.service.takeRingUpdate(update.plan) }
    }

    func keepFormerRings(_ update: RingUpdate) async {
        await answer(update) { () async throws(AlarmServiceError) in try await self.service.keepFormerRings(update.plan) }
    }

    private func answer(_ update: RingUpdate, _ change: () async throws(AlarmServiceError) -> Void) async {
        ringUpdate = nil
        do throws(AlarmServiceError) {
            try await change()
            await askAboutRingUpdates()
        } catch {
            alertError = switch error {
            case .notSaved:
                UserFacingError(
                    title: String(localized: "Couldn't Change the Alarms Using \(update.name)"),
                    message: String(localized: "They ring the way they did. Dysania asks again the next time you open it.")
                )
            case .active:
                .configIsActive(name: update.name)
            case .tooManyRings, .notScheduled:
                Self.syncProblem(error)
            }
        }
    }
}
