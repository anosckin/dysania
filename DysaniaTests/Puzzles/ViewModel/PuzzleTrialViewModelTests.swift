@testable import Dysania
import Foundation
import Testing

@MainActor @Suite(.timeLimit(.minutes(1)))
struct PuzzleTrialViewModelTests {
    private let app = TestApp(at: Calendar.dublin.at(3, 9, 22))

    private func trial(_ kind: PuzzleKind, isMine: Bool, service: PuzzleService? = nil) -> PuzzleTrialViewModel {
        PuzzleTrialViewModel(kind: kind, isMine: isMine, service: service ?? app.puzzles, pause: { _ in })
    }

    @Test func solvingOneAddsIt() async throws {
        let trial = trial(.oneLine, isMine: false)
        await trial.round?.solve(1)
        #expect(trial.step == .done)
        var settings = await app.puzzleSettings.settingsStream().makeAsyncIterator()
        #expect(try await settings.next()?.kinds.last == .oneLine)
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
