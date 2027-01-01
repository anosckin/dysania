@testable import Dysania
import Foundation
import Testing

/// Adding an alarm without the editor, like through Siri. It's 5:00 on Wednesday
/// 10 March in Dublin.
struct AddAlarmTests {
    private let app = TestApp(at: Calendar.dublin.at(3, 10, 5))
    private let config = RingConfig(id: UUID(), name: "No Excuses", rings: [20, 0])

    @Test func itIsOnAndRingsTheStandardWay() async throws {
        let alarm = try await app.service.addAlarm(.at(7), "Gym", .workdays)
        #expect(alarm.name == "Gym")
        #expect(alarm.upBy == .at(7))
        #expect(alarm.weekdays == .workdays)
        #expect(alarm.plan == .severity(.standard))
        #expect(alarm.rings == Severity.standard.rings)
        #expect(alarm.turnedOnAt == app.clock.now)
        #expect(try await app.alarms.fetchAll() == [alarm])
        #expect(app.ios.rings.count == 4)
    }

    @Test func itGetsTheConfigPickedForNewAlarms() async throws {
        try await app.service.saveConfig(config)
        try await app.standards.setNewAlarmPlan(.config(id: config.id))
        let alarm = try await app.service.addAlarm(.at(7), "", [])
        #expect(alarm.plan == .config(id: config.id))
        #expect(alarm.rings == [20, 0])
        #expect(app.ios.schedules == [.once(.at(6, 40)), .once(.at(7))])
    }

    @Test func itGoesBackToStandardWhenThatConfigIsDeleted() async throws {
        try await app.service.saveConfig(config)
        try await app.standards.setNewAlarmPlan(.config(id: config.id))
        try await app.service.deleteConfig(config.id)
        let alarm = try await app.service.addAlarm(.at(7), "", [])
        #expect(alarm.plan == .severity(.standard))
        #expect(alarm.rings == Severity.standard.rings)
    }

    @Test func nothingIsAddedWhenItCantBeStored() async throws {
        var alarms = app.alarms
        alarms.save = { _ in throw Broken() }
        await #expect(throws: AlarmServiceError.notSaved) {
            try await app.service(alarms: alarms).addAlarm(.at(7), "", [])
        }
        #expect(try await app.alarms.fetchAll().isEmpty)
        #expect(app.ios.rings.isEmpty)
    }

    /// It's stored, and the error says that it may not ring.
    @Test func oneThatIOSDidntTakeIsStillStored() async throws {
        var alarmKit = app.ios.client
        alarmKit.schedule = { _ in throw Broken() }
        await #expect(throws: AlarmServiceError.notScheduled) {
            try await app.service(alarmKit: alarmKit).addAlarm(.at(7), "", [])
        }
        #expect(try await app.alarms.fetchAll().count == 1)
    }
}
