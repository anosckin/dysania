@testable import Dysania
import Foundation
import Testing

/// What both of Siri's ways in do. It's 5:00 on Wednesday 10 March in Dublin.
struct SiriAlarmTests {
    private let app = TestApp(at: Calendar.dublin.at(3, 10, 5))

    private func add(
        _ time: DateComponents, service: AlarmService? = nil, tips: SiriTipRepository? = nil
    ) async throws(SiriAlarmError) -> (AlarmEntity, String) {
        try await SiriAlarm.add(
            time: time, label: nil, recurrence: nil, service: service ?? app.service, tips: tips ?? app.siriTip, clock: app.clock.client
        )
    }

    private func wasUsed() async throws -> Bool? {
        var stream = await app.siriTip.tipStream().makeAsyncIterator()
        return try await stream.next()?.wasUsed
    }

    @Test func itAddsTheAlarmAndSaysWhenItRings() async throws {
        let (entity, answer) = try await add(DateComponents(hour: 7))
        let alarm = try #require(try await app.alarms.fetchAll().first)
        #expect(entity.id == alarm.id)
        #expect(alarm.upBy == .at(7))
        #expect(answer.hasPrefix("Up by "))
        #expect(answer.hasSuffix(". 4 rings from \(ClockTime.at(6, 45).text)."))
    }

    @Test func theTipAboutSiriIsDoneWith() async throws {
        #expect(try await wasUsed() == false)
        _ = try await add(DateComponents(hour: 7))
        #expect(try await wasUsed() == true)
    }

    @Test func anAlarmThatWasntAddedLeavesTheTip() async throws {
        await #expect(throws: SiriAlarmError.noTime) { try await add(DateComponents()) }
        app.ios.setAllowed(false)
        await #expect(throws: SiriAlarmError.notAllowed) { try await add(DateComponents(hour: 7)) }
        #expect(try await wasUsed() == false)
        #expect(try await app.alarms.fetchAll().isEmpty)
    }

    /// The alarm matters, not the note about the tip.
    @Test func theAlarmIsAddedEvenIfThatCantBeRemembered() async throws {
        var tips = app.siriTip
        tips.markUsed = { throw Broken() }
        _ = try await add(DateComponents(hour: 7), tips: tips)
        #expect(try await app.alarms.fetchAll().count == 1)
    }
}
