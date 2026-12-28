@testable import Dysania
import Foundation
import Testing

/// Choosing the puzzles. The alarm rings at 6:50, 6:55 and 7:00 on 10 March in Dublin.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct PuzzleListViewModelTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 9, 22))

    private func list(
        settings: PuzzleSettingsRepository? = nil,
        alarms: AlarmRepository? = nil,
        service: PuzzleService? = nil
    ) -> PuzzleListViewModel {
        PuzzleListViewModel(
            repository: settings ?? app.puzzleSettings,
            alarmRepository: alarms ?? app.alarms,
            service: service ?? app.puzzles,
            time: app.clock.client
        )
    }

    private func loaded(_ list: PuzzleListViewModel) async throws {
        await list.setup()
        try await eventually("the puzzles") { if case .loaded = list.viewState { true } else { false } }
    }

    private func title(_ list: PuzzleListViewModel) -> String? {
        if case let .error(error) = list.viewState { error.title } else { nil }
    }

    // MARK: - Changing them

    @Test func whatIsNotInTheListCanBeAdded() async throws {
        let list = list()
        try await loaded(list)
        #expect(list.others == [.numbersAndLetters, .oneLine, .whichSide, .rememberSquares])
        #expect(list.isMine(.movingDots) && !list.isMine(.oneLine))
        await list.remove(.movingDots)
        try await eventually("Moving Dots to go") { list.others.contains(.movingDots) }
        #expect(list.alertError == nil)
    }

    @Test func theLastOneCantBeRemoved() async throws {
        let list = list()
        try await loaded(list)
        for kind in [PuzzleKind.missingNumber, .movingDots] { await list.remove(kind) }
        try await eventually("one to be left") { list.settings.kinds == [.rememberNumbers] }
        #expect(!list.canRemove)
    }

    @Test func theAmountChanges() async throws {
        let list = list()
        try await loaded(list)
        await list.setAmount(4)
        try await eventually("the amount") { list.settings.amount == 4 }
    }

    // MARK: - While an alarm is going

    @Test func itIsLockedFromTheFirstRingToTheLast() async throws {
        try await app.service.saveAlarm(.sample(turnedOnAt: app.clock.now))
        let list = list()
        try await loaded(list)
        #expect(!list.isLocked(at: calendar.at(3, 10, 6, 49)))
        #expect(list.isLocked(at: calendar.at(3, 10, 6, 50)))
        #expect(!list.isLocked(at: calendar.at(3, 10, 7)))
        // The screen was open since before the first ring.
        app.clock.move(to: calendar.at(3, 10, 6, 51))
        await list.setAmount(1)
        #expect(list.alertError == .puzzlesAreLocked)
        list.alertError = nil
        await list.remove(.movingDots)
        #expect(list.alertError == .puzzlesAreLocked)
        #expect(list.settings == .defaultValue)
    }

    // MARK: - Failures

    @Test func whatCouldntBeSavedIsReported() async throws {
        var service = PuzzleService.unexpected
        service.remove = { _ async throws(PuzzleServiceError) in throw .notSaved }
        service.setAmount = { _ async throws(PuzzleServiceError) in throw .notSaved }
        let list = list(service: service)
        await list.remove(.oneLine)
        #expect(list.alertError?.title == "Couldn't Remove One Line")
        await list.setAmount(9)
        #expect(list.alertError?.title == "Couldn't Change How Many to Solve")
        #expect(list.alertError?.message.contains("2") == true)
    }

    @Test func whatCantBeReadIsReported() async throws {
        var alarms = AlarmRepository.unexpected
        alarms.fetchAll = { throw Broken() }
        let blind = list(settings: .unexpected, alarms: alarms)
        await blind.setup()
        #expect(title(blind) == "Couldn't Load Your Puzzles")

        var settings = PuzzleSettingsRepository.unexpected
        settings.settingsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        let empty = list(settings: settings)
        await empty.setup()
        try await eventually("the error") { title(empty) == "Couldn't Load Your Puzzles" }
    }

    // MARK: - Trying one

    private func trial(_ kind: PuzzleKind, isMine: Bool, service: PuzzleService? = nil) -> PuzzleTrialViewModel {
        PuzzleTrialViewModel(kind: kind, isMine: isMine, service: service ?? app.puzzles, pause: { _ in })
    }

    @Test func solvingOneAddsIt() async throws {
        let list = list()
        try await loaded(list)
        let trial = trial(.oneLine, isMine: false)
        await trial.round?.solve(1)
        #expect(trial.step == .done)
        try await eventually("One Line") { list.settings.kinds.last == .oneLine }
    }

    @Test func oneThatIsThereAlreadyIsOnlyTried() async {
        let trial = trial(.movingDots, isMine: true, service: .unexpected)
        await trial.round?.solve(1)
        #expect(trial.step == .done && trial.alertError == nil)
    }

    @Test(arguments: [(.notSaved, "Couldn't Add One Line"), (.active, "Can't Change the Puzzles Yet")] as [(PuzzleServiceError, String)])
    func oneThatCouldntBeAddedCanBeAddedAgain(error: PuzzleServiceError, title: String) async {
        var service = PuzzleService.unexpected
        service.add = { _ async throws(PuzzleServiceError) in throw error }
        let trial = trial(.oneLine, isMine: false, service: service)
        await trial.round?.solve(1)
        #expect(trial.step == .notAdded && trial.alertError?.title == title)
        await trial.add()
        #expect(trial.step == .notAdded)
    }
}
