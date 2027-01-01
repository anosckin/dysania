@testable import Dysania
import Foundation
import Testing

/// Taking a built-in config off the list. It's 5:00 on 10 March in Dublin.
struct StandardConfigTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 10, 5))

    @Test func theyAreAllThereAtFirst() async throws {
        #expect(try await app.standards.fetch().kept == [.standard, .mild, .severe])
    }

    @Test func alarmsKeepTheirRingsWhenOneIsRemoved() async throws {
        let using = Alarm.sample(plan: .severity(.mild), turnedOnAt: app.clock.now)
        let other = Alarm.sample(upBy: .at(9), plan: .severity(.standard), rings: Severity.standard.rings, turnedOnAt: nil)
        try await app.service.saveAlarm(using)
        try await app.service.saveAlarm(other)
        _ = app.ios.takeCalls()
        try await app.service.removeStandardConfig(.mild)
        #expect(try await app.standards.fetch().kept == [.standard, .severe])
        var custom = using
        custom.plan = .custom
        #expect(try await app.alarms.fetchAll() == [custom, other])
        // The same rings, so iOS has nothing to change.
        #expect(app.ios.takeCalls().isEmpty)
    }

    // MARK: - Changing one

    @Test func changingOneMakesItAConfigOfYourOwn() async throws {
        let using = Alarm.sample(plan: .severity(.mild), turnedOnAt: app.clock.now)
        let other = Alarm.sample(upBy: .at(9), plan: .severity(.standard), rings: Severity.standard.rings, turnedOnAt: nil)
        try await app.service.saveAlarm(using)
        try await app.service.saveAlarm(other)
        let config = RingConfig(id: UUID(), name: "Mild", rings: [20, 0])
        try await app.service.replaceStandardConfig(.mild, config)
        #expect(try await app.standards.fetch().kept == [.standard, .severe])
        #expect(try await app.configs.fetchAll() == [config])
        var changed = using
        changed.plan = .config(id: config.id)
        changed.rings = [20, 0]
        #expect(try await app.alarms.fetchAll() == [changed, other])
        #expect(app.ios.schedules == [.once(.at(6, 40)), .once(.at(7))])
        // The alarms follow it, so there's nothing to ask.
        #expect(try await app.service.ringUpdates().isEmpty)
    }

    @Test func standardCantBeChanged() async throws {
        let config = RingConfig(id: UUID(), name: "Standard", rings: [20, 0])
        await #expect(throws: AlarmServiceError.notSaved) { try await app.service.replaceStandardConfig(.standard, config) }
        #expect(try await app.configs.fetchAll().isEmpty)
    }

    @Test func oneCantBeChangedWhileAnAlarmThatUsesItIsRinging() async throws {
        let ringing = Alarm.sample(upBy: .at(5, 30), plan: .severity(.mild), rings: [40, 0], turnedOnAt: calendar.at(3, 9, 22))
        try await app.alarms.save(ringing)
        let config = RingConfig(id: UUID(), name: "Mild", rings: [20, 0])
        await #expect(throws: AlarmServiceError.active) { try await app.service.replaceStandardConfig(.mild, config) }
        #expect(try await app.standards.fetch().kept == [.standard, .mild, .severe])
        #expect(try await app.configs.fetchAll().isEmpty)
    }

    @Test func standardAlwaysStays() async throws {
        let using = Alarm.sample(plan: .severity(.standard), rings: Severity.standard.rings, turnedOnAt: nil)
        try await app.service.saveAlarm(using)
        try await app.service.removeStandardConfig(.standard)
        #expect(try await app.standards.fetch().kept == [.standard, .mild, .severe])
        #expect(try await app.alarms.fetchAll() == [using])
    }

    @Test func oneCantBeRemovedWhileAnAlarmThatUsesItIsRinging() async throws {
        // On since yesterday, and its first ring was at 4:50.
        let ringing = Alarm.sample(upBy: .at(5, 30), plan: .severity(.mild), rings: [40, 0], turnedOnAt: calendar.at(3, 9, 22))
        try await app.alarms.save(ringing)
        await #expect(throws: AlarmServiceError.active) {
            try await app.service.removeStandardConfig(.mild)
        }
        #expect(try await app.standards.fetch().kept == [.standard, .mild, .severe])
        #expect(try await app.alarms.fetchAll() == [ringing])
    }
}
