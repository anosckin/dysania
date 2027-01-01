@testable import Dysania
import Foundation
import Testing

/// The puzzles can't change while an alarm is going. It rings at 6:50, 6:55 and 7:00 on
/// 10 March in Dublin.
@Suite(.timeLimit(.minutes(1)))
struct PuzzleServiceTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 9, 22))

    private func settings() async throws -> PuzzleSettings {
        var stream = await app.puzzleSettings.settingsStream().makeAsyncIterator()
        return try #require(try await stream.next())
    }

    @Test func theyCanChangeWhileNothingRings() async throws {
        try await app.service.saveAlarm(.sample(turnedOnAt: app.clock.now))
        try await app.puzzles.add(.oneLine)
        try await app.puzzles.remove(.missingNumber)
        try await app.puzzles.setAmount(5)
        try await app.puzzles.setOwnAmount(.oneLine, 1)
        #expect(try await settings().kinds == [.movingDots, .rememberNumbers, .oneLine])
        #expect(try await settings().amount == 5)
        #expect(try await settings().ownAmounts == [.oneLine: 1])
    }

    @Test func onceItRangTheyStayUntilYoureUp() async throws {
        try await app.service.saveAlarm(.sample(turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 52))
        await #expect(throws: PuzzleServiceError.active) { try await app.puzzles.add(.oneLine) }
        await #expect(throws: PuzzleServiceError.active) { try await app.puzzles.remove(.movingDots) }
        await #expect(throws: PuzzleServiceError.active) { try await app.puzzles.setAmount(1) }
        await #expect(throws: PuzzleServiceError.active) { try await app.puzzles.setOwnAmount(.movingDots, 1) }
        await #expect(throws: PuzzleServiceError.active) { try await app.puzzles.setOn(false) }
        #expect(try await settings() == .defaultValue)
        _ = try await app.service.endWakeUps()
        try await app.puzzles.setOn(false)
        #expect(try await !settings().isOn)
        try await app.puzzles.setOn(true)
        try await app.puzzles.setAmount(1)
        #expect(try await settings().amount == 1)
    }

    /// That only makes it harder, so there's nothing to get out of.
    @Test func theyCanBeTurnedOnWhileItRings() async throws {
        try await app.puzzles.setOn(false)
        try await app.service.saveAlarm(.sample(turnedOnAt: app.clock.now))
        app.clock.move(to: calendar.at(3, 10, 6, 52))
        try await app.puzzles.setOn(true)
        #expect(try await settings().isOn)
    }

    @Test func aChangeThatIsLostIsReported() async throws {
        var broken = PuzzleSettingsRepository.unexpected
        broken.add = { _ in throw Broken() }
        let service = PuzzleService.live(settingsRepository: broken, alarmRepository: app.alarms, time: app.clock.client)
        await #expect(throws: PuzzleServiceError.notSaved) { try await service.add(.oneLine) }
        broken.setOn = { _ in throw Broken() }
        let off = PuzzleService.live(settingsRepository: broken, alarmRepository: app.alarms, time: app.clock.client)
        await #expect(throws: PuzzleServiceError.notSaved) { try await off.setOn(true) }
        await #expect(throws: PuzzleServiceError.notSaved) { try await off.setOn(false) }

        // Without the alarms there's no telling if one is going.
        var alarms = AlarmRepository.unexpected
        alarms.fetchAll = { throw Broken() }
        let blind = PuzzleService.live(settingsRepository: .unexpected, alarmRepository: alarms, time: app.clock.client)
        await #expect(throws: PuzzleServiceError.notSaved) { try await blind.setAmount(1) }
    }
}
