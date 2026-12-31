@testable import Dysania
import Foundation
import Testing

/// Stop and "I'm Up" on the alert. It's 6:55 on 10 March in Dublin. The rings at 6:50
/// and 6:55 are both going off, and 7:00 is still to come.
struct RingingTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 9, 12))

    private func sleepThroughTheFirst() async throws -> Alarm {
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        try await app.service.saveAlarm(alarm)
        app.clock.move(to: calendar.at(3, 10, 6, 55))
        #expect(app.ios.ring() == 2)
        _ = app.ios.takeCalls()
        return alarm
    }

    // MARK: - Stop

    @Test func stoppingEndsEverythingThatRingsAndLeavesTheRest() async throws {
        let alarm = try await sleepThroughTheFirst()
        try await app.service.stopRinging()
        #expect(app.ios.takeCalls() == [10, 5].map { .stop(SystemRing.id(alarmId: alarm.id, name: "", ring: $0)) })
        #expect(app.ios.schedules == [.once(.at(7))])
        // It doesn't count as being up.
        #expect(try await app.alarms.fetchAll() == [alarm])
    }

    /// Stopping a ring is a chance to bring back the ones "I'm Up" kept quiet.
    @Test func stoppingAlsoSyncs() async throws {
        _ = try await sleepThroughTheFirst()
        try await app.alarms.save(.sample(upBy: .at(9), rings: [0], turnedOnAt: app.clock.now))
        try await app.service.stopRinging()
        #expect(app.ios.schedules == [.once(.at(7)), .once(.at(9))])
    }

    @Test func stoppingSaysSoWhenIOSDoesnt() async throws {
        _ = try await sleepThroughTheFirst()
        var ios = app.ios.client
        ios.stop = { _ in throw Broken() }
        await #expect(throws: AlarmServiceError.notScheduled) { try await app.service(alarmKit: ios).stopRinging() }
        ios.rings = { throw Broken() }
        await #expect(throws: AlarmServiceError.notScheduled) { try await app.service(alarmKit: ios).stopRinging() }
    }

    // MARK: - "I'm Up" on the alert

    /// How many answers wait to be heard. A cancelled task reads what's there and then
    /// stops listening, instead of waiting for more.
    private func answers(in stream: AsyncStream<Void>) async -> Int {
        await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            var count = 0
            for await _ in stream { count += 1 }
            return count
        }.value
    }

    @Test func anAnswerStopsTheRingAndReachesTheApp() async throws {
        _ = try await sleepThroughTheFirst()
        let stream = await app.service.ringAnswers()
        try await app.service.answerRing()
        #expect(app.ios.ringing.isEmpty)
        #expect(app.ios.schedules == [.once(.at(7))])
        // The app hears every one while it's open.
        try await app.service.answerRing()
        #expect(await answers(in: stream) == 2)
    }

    @Test func anAnswerFromBeforeTheAppListensIsKept() async throws {
        try await app.service.answerRing()
        try await app.service.answerRing()
        // However many there were, there's one morning to get up from.
        #expect(await answers(in: app.service.ringAnswers()) == 1)
        #expect(await answers(in: app.service.ringAnswers()) == 0)
    }

    @Test func anAnswerAfterTheAppStoppedListeningIsKept() async throws {
        #expect(await answers(in: app.service.ringAnswers()) == 0)
        try await app.service.answerRing()
        #expect(await answers(in: app.service.ringAnswers()) == 1)
    }

    @Test func anAnswerThatWasHeardDoesntComeBack() async throws {
        let stream = await app.service.ringAnswers()
        try await app.service.answerRing()
        #expect(await answers(in: stream) == 1)
        #expect(await answers(in: app.service.ringAnswers()) == 0)
    }

    @Test func theAppHearsAnAnswerEvenWhenIOSCantStopTheRing() async throws {
        _ = try await sleepThroughTheFirst()
        var ios = app.ios.client
        ios.stop = { _ in throw Broken() }
        let service = app.service(alarmKit: ios)
        await #expect(throws: AlarmServiceError.notScheduled) { try await service.answerRing() }
        #expect(await answers(in: service.ringAnswers()) == 1)
    }
}
