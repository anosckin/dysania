@testable import Dysania
import Foundation
import Synchronization
import Testing

/// The puzzles in Settings. The alarm rings at 6:50, 6:55 and 7:00 on 10 March in Dublin.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct PuzzleSectionsViewModelTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 9, 22))

    private func section(
        puzzles: PuzzleSettingsRepository? = nil,
        alarms: AlarmRepository? = nil,
        service: PuzzleService? = nil,
        voiceOver: FakeVoiceOver = FakeVoiceOver()
    ) -> PuzzleSectionsViewModel {
        PuzzleSectionsViewModel(
            repository: puzzles ?? app.puzzleSettings,
            alarmRepository: alarms ?? app.alarms,
            service: service ?? app.puzzles,
            voiceOver: voiceOver.client,
            time: app.clock.client
        )
    }

    private func loaded(_ section: PuzzleSectionsViewModel) async throws {
        await section.setup()
        try #require(title(section) == nil)
    }

    private func title(_ section: PuzzleSectionsViewModel) -> String? {
        if case let .error(error) = section.viewState { error.title } else { nil }
    }

    // MARK: - Loading

    @Test func itLoadsOnlyOnce() async {
        let reads = Mutex(0)
        var alarms = app.alarms
        alarms.fetchAll = { reads.withLock { $0 += 1 }; return [] }
        let section = section(alarms: alarms)
        await section.setup()
        await section.setup()
        #expect(reads.withLock { $0 } == 1)
    }

    @Test func whatCantBeReadIsReported() async {
        var puzzles = PuzzleSettingsRepository.unexpected
        puzzles.fetch = { throw Broken() }
        var alarms = AlarmRepository.unexpected
        alarms.fetchAll = { throw Broken() }
        for blind in [section(puzzles: puzzles, alarms: .unexpected), section(alarms: alarms)] {
            await blind.setup()
            #expect(title(blind) == "Couldn't Load Your Settings")
        }
    }

    /// What's still coming in doesn't make it look whole again.
    @Test func whatBreaksLaterIsReportedToo() async throws {
        var alarms = app.alarms
        alarms.alarmsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        var puzzles = app.puzzleSettings
        puzzles.settingsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        for broken in [section(alarms: alarms), section(puzzles: puzzles)] {
            await broken.setup()
            try await eventually("the error") { title(broken) == "Couldn't Load Your Settings" }
            try await app.puzzles.setAmount(broken.settings.amount == 3 ? 4 : 3)
            #expect(title(broken) == "Couldn't Load Your Settings")
        }
    }

    @Test func itStopsFollowingWhenItsGone() async throws {
        let ended = Mutex(0)
        var alarms = app.alarms
        alarms.alarmsStream = { AsyncThrowingStream { $0.onTermination = { _ in ended.withLock { $0 += 1 } } } }
        var puzzles = app.puzzleSettings
        puzzles.settingsStream = { AsyncThrowingStream { $0.onTermination = { _ in ended.withLock { $0 += 1 } } } }
        var section: PuzzleSectionsViewModel? = section(puzzles: puzzles, alarms: alarms)
        await section?.setup()
        weak let gone = section
        section = nil
        try await eventually("the section to go") { gone == nil }
        try await eventually("the streams to end") { ended.withLock { $0 } == 2 }
    }

    // MARK: - Puzzles

    @Test func aPuzzleThatIsTakenOutCanBeAddedAgain() async throws {
        let section = section()
        try await loaded(section)
        #expect(section.otherPuzzles == [.numbersAndLetters, .oneLine, .whichSide, .rememberSquares])
        #expect(section.isMine(.movingDots) && !section.isMine(.oneLine))
        await section.remove(.movingDots)
        try await eventually("Moving Dots to go") { section.otherPuzzles.contains(.movingDots) }
        #expect(section.alertError == nil)
    }

    @Test(arguments: PuzzleKind.allCases)
    func withoutVoiceOverAPuzzleJustOpens(kind: PuzzleKind) async {
        let section = section()
        await section.open(kind)
        #expect(section.trying == kind && section.confirming == nil)
    }

    /// Before the puzzle and not after, because it can't be solved without seeing it.
    @Test(arguments: PuzzleKind.allCases)
    func withVoiceOverItAsksFirstIfItDoesntWork(kind: PuzzleKind) async {
        let section = section(voiceOver: FakeVoiceOver(isOn: true))
        await section.open(kind)
        let needsSight = [.movingDots, .oneLine].contains(kind)
        #expect(section.confirming == (needsSight ? kind : nil))
        #expect(section.trying == (needsSight ? nil : kind))
    }

    @Test func theLastPuzzleCantBeRemoved() async throws {
        let section = section()
        try await loaded(section)
        for kind in [PuzzleKind.missingNumber, .movingDots] { await section.remove(kind) }
        try await eventually("one to be left") { section.settings.kinds == [.rememberNumbers] }
        #expect(!section.canRemovePuzzle)
    }

    @Test func theAmountChanges() async throws {
        let section = section()
        try await loaded(section)
        await section.setAmount(4)
        try await eventually("the amount") { section.settings.amount == 4 }
    }

    @Test func oneKindGetsItsOwnAmountAndLosesItAgain() async throws {
        let section = section()
        try await loaded(section)
        await section.setOwnAmount(.movingDots, 1)
        try await eventually("its own amount") { section.settings.amount(for: .movingDots) == 1 }
        #expect(section.settings.amount(for: .missingNumber) == 2)
        await section.setOwnAmount(.movingDots, nil)
        try await eventually("the amount of the others") { section.settings.amount(for: .movingDots) == 2 }
        #expect(section.alertError == nil)
    }

    @Test func thePuzzlesAreLockedFromTheFirstRingToTheLast() async throws {
        try await app.service.saveAlarm(.sample(turnedOnAt: app.clock.now))
        let section = section()
        try await loaded(section)
        #expect(!section.isLocked(at: calendar.at(3, 10, 6, 49)))
        #expect(section.isLocked(at: calendar.at(3, 10, 6, 50)))
        #expect(!section.isLocked(at: calendar.at(3, 10, 7)))
        // The screen was open since before the first ring.
        app.clock.move(to: calendar.at(3, 10, 6, 51))
        await section.setAmount(1)
        #expect(section.alertError == .puzzlesAreLocked)
        section.alertError = nil
        await section.setOwnAmount(.movingDots, 1)
        #expect(section.alertError == .puzzlesAreLocked)
        section.alertError = nil
        await section.remove(.movingDots)
        #expect(section.alertError == .puzzlesAreLocked)
        section.alertError = nil
        await section.setPuzzlesOn(false)
        #expect(section.alertError == .puzzlesCantTurnOff)
        #expect(section.settings == .defaultValue)
    }

    @Test func thePuzzlesTurnOffAndOn() async throws {
        let section = section()
        try await loaded(section)
        #expect(section.settings.isOn)
        await section.setPuzzlesOn(false)
        try await eventually("the puzzles to be off") { !section.settings.isOn }
        await section.setPuzzlesOn(true)
        try await eventually("the puzzles to be on") { section.settings.isOn }
        #expect(section.alertError == nil)
    }

    @Test func whatCouldntBeSavedIsReported() async throws {
        var service = PuzzleService.unexpected
        service.setOn = { _ async throws(PuzzleServiceError) in throw .notSaved }
        service.remove = { _ async throws(PuzzleServiceError) in throw .notSaved }
        service.setAmount = { _ async throws(PuzzleServiceError) in throw .notSaved }
        service.setOwnAmount = { _, _ async throws(PuzzleServiceError) in throw .notSaved }
        let section = section(service: service)
        await section.setPuzzlesOn(false)
        #expect(section.alertError?.title == "Couldn't Turn Off the Puzzles")
        await section.setPuzzlesOn(true)
        #expect(section.alertError?.title == "Couldn't Turn On the Puzzles")
        await section.remove(.oneLine)
        #expect(section.alertError?.title == "Couldn't Remove One Line")
        await section.setAmount(9)
        #expect(section.alertError?.title == "Couldn't Change How Many to Solve")
        #expect(section.alertError?.message.contains("2") == true)
        await section.setOwnAmount(.movingDots, 9)
        #expect(section.alertError?.title == "Couldn't Change Moving Dots")
        #expect(section.alertError?.message.contains("2") == true)
    }
}
