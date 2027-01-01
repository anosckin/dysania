@testable import Dysania
import Foundation
import Synchronization
import Testing

/// The puzzles in Settings. The alarm rings at 6:50, 6:55 and 7:00 on 10 March in Dublin.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct PuzzleSectionsViewModelTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 9, 22))

    /// The way Settings makes it: with what's stored already in it.
    private func section(
        puzzles: PuzzleSettingsRepository? = nil,
        alarms: AlarmRepository? = nil,
        service: PuzzleService? = nil,
        voiceOver: FakeVoiceOver = FakeVoiceOver()
    ) async throws -> PuzzleSectionsViewModel {
        try await PuzzleSectionsViewModel(
            settings: app.puzzleSettings.fetch(),
            alarms: app.alarms.fetchAll(),
            repository: puzzles ?? app.puzzleSettings,
            alarmRepository: alarms ?? app.alarms,
            service: service ?? app.puzzles,
            voiceOver: voiceOver.client,
            time: app.clock.client
        )
    }

    private func loaded(_ section: PuzzleSectionsViewModel) async throws {
        section.startWatching {}
    }

    // MARK: - Following

    /// It can't show that by itself. Settings does, for the whole screen.
    @Test func whatBreaksLaterIsHandedToTheScreen() async throws {
        var alarms = app.alarms
        alarms.alarmsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        var puzzles = app.puzzleSettings
        puzzles.settingsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        for broken in try await [section(alarms: alarms), section(puzzles: puzzles)] {
            var failures = 0
            broken.startWatching { failures += 1 }
            try await eventually("the failure") { failures == 1 }
        }
    }

    @Test func itStopsFollowingWhenItsGone() async throws {
        let ended = Mutex(0)
        var alarms = app.alarms
        alarms.alarmsStream = { AsyncThrowingStream { $0.onTermination = { _ in ended.withLock { $0 += 1 } } } }
        var puzzles = app.puzzleSettings
        puzzles.settingsStream = { AsyncThrowingStream { $0.onTermination = { _ in ended.withLock { $0 += 1 } } } }
        var section: PuzzleSectionsViewModel? = try await section(puzzles: puzzles, alarms: alarms)
        section?.startWatching {}
        weak let gone = section
        section = nil
        try await eventually("the section to go") { gone == nil }
        try await eventually("the streams to end") { ended.withLock { $0 } == 2 }
    }

    // MARK: - Puzzles

    @Test func aPuzzleThatIsTakenOutCanBeAddedAgain() async throws {
        let section = try await section()
        try await loaded(section)
        #expect(section.otherPuzzles == [.numbersAndLetters, .oneLine, .whichSide, .rememberSquares])
        #expect(section.isMine(.movingDots) && !section.isMine(.oneLine))
        await section.remove(.movingDots)
        try await eventually("Moving Dots to go") { section.otherPuzzles.contains(.movingDots) }
        #expect(section.alertError == nil)
    }

    @Test(arguments: PuzzleKind.allCases)
    func withoutVoiceOverAPuzzleJustOpens(kind: PuzzleKind) async throws {
        let section = try await section()
        await section.open(kind)
        #expect(section.trying == kind && section.confirming == nil)
    }

    /// Before the puzzle and not after, because it can't be solved without seeing it.
    @Test(arguments: PuzzleKind.allCases)
    func withVoiceOverItAsksFirstIfItDoesntWork(kind: PuzzleKind) async throws {
        let section = try await section(voiceOver: FakeVoiceOver(isOn: true))
        await section.open(kind)
        let needsSight = [.movingDots, .oneLine].contains(kind)
        #expect(section.confirming == (needsSight ? kind : nil))
        #expect(section.trying == (needsSight ? nil : kind))
    }

    @Test func theLastPuzzleCantBeRemoved() async throws {
        let section = try await section()
        try await loaded(section)
        for kind in [PuzzleKind.missingNumber, .movingDots] { await section.remove(kind) }
        try await eventually("one to be left") { section.settings.kinds == [.rememberNumbers] }
        #expect(!section.canRemovePuzzle)
    }

    @Test func theAmountChanges() async throws {
        let section = try await section()
        try await loaded(section)
        await section.setAmount(4)
        try await eventually("the amount") { section.settings.amount == 4 }
    }

    @Test func oneKindGetsItsOwnAmountAndLosesItAgain() async throws {
        let section = try await section()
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
        let section = try await section()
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
        let section = try await section()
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
        let section = try await section(service: service)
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
