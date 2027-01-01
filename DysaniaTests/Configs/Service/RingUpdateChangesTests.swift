@testable import Dysania
import Foundation
import Testing

/// A config changed somewhere else, and alarms here still ring the old way. It's 5:00 on
/// 10 March in Dublin.
struct RingUpdateChangesTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 10, 5))
    private let standard = RingPlan.severity(.standard)

    /// Two alarms with Standard's older rings, one with today's and one set by hand.
    private func save() async throws -> (behind: [Alarm], others: [Alarm]) {
        let behind = [
            Alarm.sample(upBy: .at(8), plan: standard, rings: [30, 20, 10, 0], turnedOnAt: app.clock.now),
            .sample(upBy: .at(9), plan: standard, rings: [30, 20, 10, 0], turnedOnAt: nil)
        ]
        let others = [
            Alarm.sample(upBy: .at(10), plan: standard, rings: Severity.standard.rings, turnedOnAt: nil),
            .sample(upBy: .at(11), plan: .custom, rings: [30, 20, 10, 0], turnedOnAt: nil)
        ]
        for alarm in behind + others {
            try await app.alarms.save(alarm)
        }
        try await app.service.sync()
        _ = app.ios.takeCalls()
        return (behind, others)
    }

    @Test func itsAskedAboutOnce() async throws {
        _ = try await save()
        #expect(try await app.configService.ringUpdates() == [
            RingUpdate(plan: standard, name: "Standard", rings: [15, 10, 5, 0], formerRings: [30, 20, 10, 0], alarmCount: 2)
        ])
    }

    @Test func takingItGivesTheAlarmsTodaysRings() async throws {
        let (behind, others) = try await save()
        try await app.configService.takeRingUpdate(standard)
        let updated = behind.map { alarm in
            var alarm = alarm
            alarm.rings = Severity.standard.rings
            return alarm
        }
        #expect(try await app.alarms.fetchAll() == updated + others)
        #expect(app.ios.schedules == [.once(.at(7, 45)), .once(.at(7, 50)), .once(.at(7, 55)), .once(.at(8))])
        #expect(try await app.configService.ringUpdates().isEmpty)
    }

    @Test func keepingMakesThemCustom() async throws {
        let (behind, others) = try await save()
        try await app.configService.keepFormerRings(standard)
        let kept = behind.map { alarm in
            var alarm = alarm
            alarm.plan = .custom
            return alarm
        }
        #expect(try await app.alarms.fetchAll() == kept + others)
        // The same rings, so iOS has nothing to change.
        #expect(app.ios.takeCalls().isEmpty)
        #expect(try await app.configService.ringUpdates().isEmpty)
    }

    @Test func aConfigOfYourOwnWorksTheSameWay() async throws {
        let config = RingConfig(id: UUID(), name: "No Excuses", rings: [20, 0])
        try await app.configService.save(config)
        // As if the config came from another device with other rings.
        let alarm = Alarm.sample(plan: .config(id: config.id), rings: [40, 0], turnedOnAt: nil)
        try await app.alarms.save(alarm)
        #expect(try await app.configService.ringUpdates().map(\.name) == ["No Excuses"])
        try await app.configService.takeRingUpdate(.config(id: config.id))
        #expect(try await app.alarms.fetch(alarm.id)?.rings == [20, 0])
    }

    @Test func nothingIsAskedWhileAnAlarmHasRingsToGo() async throws {
        _ = try await save()
        // 8:00's first ring was at 7:30.
        app.clock.move(to: calendar.at(3, 10, 7, 40))
        #expect(try await app.configService.ringUpdates().isEmpty)
        await #expect(throws: AlarmServiceError.active) { try await app.configService.takeRingUpdate(standard) }
        await #expect(throws: AlarmServiceError.active) { try await app.configService.keepFormerRings(standard) }
        app.clock.move(to: calendar.at(3, 10, 8, 30))
        #expect(try await app.configService.ringUpdates().count == 1)
    }

    @Test func nothingIsAskedWhileTheLastRingIsStillGoing() async throws {
        _ = try await save()
        app.clock.move(to: calendar.at(3, 10, 8))
        #expect(app.ios.ring() > 0)
        #expect(try await app.configService.ringUpdates().isEmpty)
    }

    @Test func aFailedAnswerChangesNothing() async throws {
        let (behind, others) = try await save()
        var broken = app.alarms
        broken.saveTogether = { _ in throw Broken() }
        let service = app.configService(alarms: broken, alarmKit: .unexpected)
        await #expect(throws: AlarmServiceError.notSaved) { try await service.takeRingUpdate(standard) }
        await #expect(throws: AlarmServiceError.notSaved) { try await service.keepFormerRings(standard) }
        #expect(try await app.alarms.fetchAll() == behind + others)
    }
}
