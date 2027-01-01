@testable import Dysania
import Foundation
import Testing

/// "I'm Up" once an alarm has rung. It's 10 March in Dublin, and the alarm is for
/// 7:00 with rings from 6:50.
@Suite(.timeLimit(.minutes(1)))
struct GetUpTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 9, 22))

    private func ringing() async throws -> Alarm {
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        try await app.service.saveAlarm(alarm)
        app.clock.move(to: calendar.at(3, 10, 6, 52))
        return alarm
    }

    @Test func withThePuzzlesOnTheRingsStay() async throws {
        _ = try await ringing()
        #expect(try await app.service.getUp() == .puzzles)
        #expect(try await app.service.hasRingsLeft())
    }

    @Test func withThePuzzlesOffTheRingsEnd() async throws {
        try await app.puzzleSettings.setOn(false)
        let alarm = try await ringing()
        #expect(try await app.service.getUp() == .ended)
        #expect(try await !app.service.hasRingsLeft())
        #expect(try await app.alarms.fetch(alarm.id)?.turnedOnAt == nil)
    }

    /// Nobody gets out of them because of a database that can't be read.
    @Test func puzzlesThatCantBeReadAreStillAsked() async throws {
        _ = try await ringing()
        var puzzles = PuzzleSettingsRepository.unexpected
        puzzles.fetch = { throw Broken() }
        #expect(try await app.service(puzzles: puzzles).getUp() == .puzzles)
        #expect(try await app.service.hasRingsLeft())
    }

    @Test func ringsThatCouldntBeStoppedAreReported() async throws {
        try await app.puzzleSettings.setOn(false)
        _ = try await ringing()
        var alarms = app.alarms
        alarms.saveTogether = { _ in throw Broken() }
        await #expect(throws: AlarmServiceError.notSaved) { try await app.service(alarms: alarms).getUp() }
        #expect(try await app.service.hasRingsLeft())
    }
}
