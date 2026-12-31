import class AlarmKit.AlarmManager
@testable import Dysania
import Foundation
import Synchronization
import Testing

/// Making iOS match what's stored. It's 5:00 on Wednesday 10 March in Dublin, unless
/// a test moves the clock.
struct AlarmSyncTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 10, 5))

    private func id(_ alarm: Alarm, _ ring: Int) -> UUID {
        SystemRing.id(alarmId: alarm.id, name: "", ring: ring)
    }

    // MARK: - Rings from when they took up to an hour

    @Test func anAlarmWithTheOldBuiltInRingsGetsTodays() async throws {
        let severe = Alarm.sample(plan: .severity(.severe), rings: [60, 45, 30, 20, 15, 10, 5, 0], turnedOnAt: nil)
        let standard = Alarm.sample(upBy: .at(9), plan: .severity(.standard), rings: [30, 20, 10, 5, 0], turnedOnAt: app.clock.now)
        try await app.alarms.save(severe)
        try await app.alarms.save(standard)
        try await app.service.sync()
        #expect(try await app.alarms.fetch(severe.id)?.rings == Severity.severe.rings)
        #expect(try await app.alarms.fetch(standard.id)?.rings == [30, 20, 10, 0])
        #expect(app.ios.schedules == [.once(.at(8, 30)), .once(.at(8, 40)), .once(.at(8, 50)), .once(.at(9))])
    }

    @Test func ringsSetByHandStayAsTheyAre() async throws {
        let custom = Alarm.sample(plan: .custom, rings: [60, 45, 30, 20, 15, 10, 5, 0], turnedOnAt: nil)
        try await app.alarms.save(custom)
        try await app.service.sync()
        #expect(try await app.alarms.fetch(custom.id) == custom)
    }

    @Test func anAlarmInTheMiddleOfTheOldRingsKeepsThemForNow() async throws {
        // On since yesterday, and its first ring was at 4:30.
        let ringing = Alarm.sample(
            upBy: .at(5, 30), plan: .severity(.severe), rings: [60, 45, 30, 20, 15, 10, 5, 0], turnedOnAt: calendar.at(3, 9, 22)
        )
        try await app.alarms.save(ringing)
        try await app.service.sync()
        #expect(try await app.alarms.fetch(ringing.id) == ringing)
    }

    // MARK: - What's scheduled, cancelled and left alone

    @Test func everyStoredAlarmIsScheduledFirstRingFirst() async throws {
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        try await app.alarms.save(alarm)
        try await app.alarms.save(.sample(turnedOnAt: nil))
        try await app.service.sync()
        #expect(app.ios.takeCalls() == [.schedule(id(alarm, 10)), .schedule(id(alarm, 5)), .schedule(id(alarm, 0))])
        #expect(app.ios.schedules == [.once(.at(6, 50)), .once(.at(6, 55)), .once(.at(7))])
    }

    @Test func aSecondSyncChangesNothing() async throws {
        try await app.alarms.save(.sample(turnedOnAt: app.clock.now))
        try await app.alarms.save(.sample(weekdays: .workdays, turnedOnAt: app.clock.now))
        try await app.service.sync()
        #expect(app.ios.takeCalls().count == 6)
        try await app.service.sync()
        #expect(app.ios.takeCalls().isEmpty)
    }

    @Test func ringsWithoutAnAlarmAreCancelled() async throws {
        app.ios.add(ScheduledRing(id: UUID(), schedule: .weekly(.at(3), .everyDay), isRinging: false))
        // One the app never sets, so its schedule can't be read.
        app.ios.add(ScheduledRing(id: UUID(), schedule: nil, isRinging: false))
        try await app.service.sync()
        #expect(app.ios.rings.isEmpty)
    }

    @Test func aRingWithAnotherScheduleIsSetAgain() async throws {
        let alarm = Alarm.sample(rings: [0], turnedOnAt: app.clock.now)
        try await app.alarms.save(alarm)
        for wrong in [.once(.at(8)), .weekly(.at(7), .everyDay), nil] as [SystemRing.Schedule?] {
            app.ios.add(ScheduledRing(id: id(alarm, 0), schedule: wrong, isRinging: false))
            try await app.service.sync()
            #expect(app.ios.takeCalls() == [.cancel(id(alarm, 0)), .schedule(id(alarm, 0))])
            try app.ios.client.cancel(id(alarm, 0))
            _ = app.ios.takeCalls()
        }
    }

    /// iOS only has room for so many.
    @Test func oldRingsMakeRoomBeforeNewOnesAreAdded() async throws {
        app.ios.setRoom(for: 3)
        var alarm = Alarm.sample(turnedOnAt: app.clock.now)
        try await app.service.saveAlarm(alarm)
        alarm.upBy = .at(8)
        try await app.service.saveAlarm(alarm)
        #expect(app.ios.schedules == [.once(.at(7, 50)), .once(.at(7, 55)), .once(.at(8))])
    }

    // MARK: - Rings whose time has come

    @Test func aRingThatIsLateIsLeftAlone() async throws {
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        try await app.service.saveAlarm(alarm)
        _ = app.ios.takeCalls()
        app.clock.move(to: calendar.at(3, 10, 6, 50, 30))
        try await app.service.sync()
        #expect(app.ios.takeCalls().isEmpty)
        #expect(app.ios.ring() == 1)
    }

    @Test func aRingThatWentOffIsntAddedForTomorrow() async throws {
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        try await app.service.saveAlarm(alarm)
        for minute in [50, 55, 60] {
            app.clock.move(to: calendar.at(3, 10, 6, minute))
            app.ios.ring()
            try await app.service.stopRinging()
        }
        #expect(app.ios.rings.isEmpty)
    }

    /// "I'm Up" was a week ago. Now 6:50 is ringing and iOS is late with 6:55.
    @Test func aRingThatComesBackAndIsLateIsLeftAlone() async throws {
        try await app.service.saveAlarm(comingBack)
        app.clock.move(to: calendar.at(3, 17, 6, 50))
        #expect(app.ios.ring() == 1)
        app.clock.move(to: calendar.at(3, 17, 6, 55, 20))
        try await app.service.stopRinging()
        #expect(app.ios.ring() == 1)
    }

    @Test func aRingThatComesBackIsOnlyWaitedForWhileItsAlarmIsOn() async throws {
        try await app.service.saveAlarm(comingBack)
        try await app.alarms.turnOff(comingBack.id)
        app.clock.move(to: calendar.at(3, 17, 6, 50, 20))
        try await app.service.sync()
        #expect(app.ios.rings.isEmpty)
    }

    @Test func aRingThatComesBackIsntWaitedForForever() async throws {
        try await app.service.saveAlarm(comingBack)
        app.clock.move(to: calendar.at(3, 17, 7, 30))
        try await app.service.sync()
        #expect(app.ios.schedules == [
            .weekly(.at(6, 50), [.wednesday]), .weekly(.at(6, 55), [.wednesday]), .weekly(.at(7), [.wednesday])
        ])
    }

    private let comingBack = Alarm.sample(
        weekdays: [.wednesday], turnedOnAt: Calendar.dublin.at(3, 1, 12), quietUntil: Calendar.dublin.at(3, 10, 7)
    )

    // MARK: - What's ringing now

    @Test func aRingOfAnAlarmThatIsOnKeepsRinging() async throws {
        let alarm = Alarm.sample(weekdays: .everyDay, turnedOnAt: app.clock.now)
        try await app.service.saveAlarm(alarm)
        app.clock.move(to: calendar.at(3, 10, 6, 50))
        app.ios.ring()
        _ = app.ios.takeCalls()
        try await app.service.sync()
        #expect(app.ios.ringing == [id(alarm, 10)])
        #expect(app.ios.takeCalls().isEmpty)
    }

    @Test func theLastRingKeepsRingingAfterTheAlarmIsOver() async throws {
        let alarm = Alarm.sample(rings: [0], turnedOnAt: app.clock.now)
        try await app.service.saveAlarm(alarm)
        app.clock.move(to: calendar.at(3, 10, 7))
        app.ios.ring()
        app.clock.move(to: calendar.at(3, 10, 7, 45))
        try await app.service.sync()
        #expect(app.ios.ringing == [id(alarm, 0)])
    }

    @Test func aRingStopsWhenItsAlarmIsOffQuietOrGone() async throws {
        let changes: [@Sendable (UUID) async throws -> Void] = [
            { [app] in try await app.alarms.turnOff($0) },
            { [app] in try await app.alarms.delete($0) },
            { [app, calendar] in try await app.alarms.setQuietUntil(calendar.at(3, 10, 7), $0) }
        ]
        for change in changes {
            app.clock.move(to: calendar.at(3, 10, 5))
            let alarm = Alarm.sample(weekdays: .everyDay, turnedOnAt: app.clock.now)
            try await app.service.saveAlarm(alarm)
            app.clock.move(to: calendar.at(3, 10, 6, 50))
            app.ios.ring()
            _ = app.ios.takeCalls()
            try await change(alarm.id)
            try await app.service.sync()
            #expect(app.ios.takeCalls().first == .stop(id(alarm, 10)))
            #expect(app.ios.ringing.isEmpty)
            try await app.alarms.delete(alarm.id)
            try await app.service.sync()
        }
    }

    // MARK: - Not allowed to ring

    @Test func withoutPermissionIOSIsLeftAlone() async throws {
        var ios = AlarmKitClient.unexpected
        ios.authorizationState = { .denied }
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        // The change itself is still stored.
        try await app.service(alarmKit: ios).saveAlarm(alarm)
        #expect(try await app.alarms.fetchAll() == [alarm])
    }

    @Test func oncePermissionIsBackEverythingIsScheduled() async throws {
        app.ios.setAllowed(false)
        try await app.service.saveAlarm(.sample(turnedOnAt: app.clock.now))
        #expect(app.ios.rings.isEmpty)
        app.ios.setAllowed(true)
        try await app.service.sync()
        #expect(app.ios.rings.count == 3)
    }

    // MARK: - Failures

    @Test func whatIOSHasStaysWhenTheAlarmsCantBeRead() async throws {
        try await app.service.saveAlarm(.sample(turnedOnAt: app.clock.now))
        _ = app.ios.takeCalls()
        var alarms = app.alarms
        alarms.fetchAll = { throw Broken() }
        await #expect(throws: AlarmServiceError.notScheduled) { try await app.service(alarms: alarms).sync() }
        #expect(app.ios.takeCalls().isEmpty)
        #expect(app.ios.rings.count == 3)
    }

    @Test func eachStepThatFailsIsReported() async throws {
        let alarm = Alarm.sample(turnedOnAt: app.clock.now)
        try await app.alarms.save(alarm)
        app.ios.add(ScheduledRing(id: UUID(), schedule: .once(.at(3)), isRinging: false))
        app.ios.add(ScheduledRing(id: UUID(), schedule: .once(.at(4)), isRinging: true))
        let failures: [(inout AlarmKitClient) -> Void] = [
            { $0.rings = { throw Broken() } },
            { $0.stop = { _ in throw Broken() } },
            { $0.cancel = { _ in throw Broken() } },
            { $0.schedule = { _ in throw Broken() } }
        ]
        for fail in failures {
            var ios = app.ios.client
            fail(&ios)
            await #expect(throws: AlarmServiceError.notScheduled) { try await app.service(alarmKit: ios).sync() }
        }
    }

    @Test func whatFitsIsScheduledWhenIOSRunsOutOfRoom() async throws {
        app.ios.setRoom(for: 4)
        try await app.alarms.save(.sample(upBy: .at(7), turnedOnAt: app.clock.now))
        try await app.alarms.save(.sample(upBy: .at(8), turnedOnAt: app.clock.now))
        await #expect(throws: AlarmServiceError.tooManyRings) { try await app.service.sync() }
        #expect(app.ios.schedules == [.once(.at(6, 50)), .once(.at(6, 55)), .once(.at(7)), .once(.at(7, 50))])
        // With room again, the next sync adds the rest and leaves these alone.
        app.ios.setRoom(for: 6)
        _ = app.ios.takeCalls()
        try await app.service.sync()
        #expect(app.ios.takeCalls().count == 2)
        #expect(app.ios.rings.count == 6)
    }

    @Test func aSyncAfterAFailedOneStillRuns() async throws {
        try await app.alarms.save(.sample(turnedOnAt: app.clock.now))
        let isBroken = Mutex(true)
        var ios = app.ios.client
        ios.schedule = { [app] ring in
            if isBroken.withLock({ $0 }) { throw Broken() }
            try await app.ios.client.schedule(ring)
        }
        let service = app.service(alarmKit: ios)
        await #expect(throws: AlarmServiceError.notScheduled) { try await service.sync() }
        isBroken.withLock { $0 = false }
        try await service.sync()
        #expect(app.ios.rings.count == 3)
    }

    // MARK: - One at a time

    @Test func aSyncWaitsForTheOneBeforeIt() async throws {
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        let (started, start) = AsyncStream.makeStream(of: Void.self)
        let (saved, save) = AsyncStream.makeStream(of: Void.self)
        let steps = Mutex<[String]>([])
        var alarms = app.alarms
        alarms.save = { [app] in try await app.alarms.save($0); save.yield() }
        alarms.fetchAll = { [app] in
            steps.withLock { $0.append("read") }
            return try await app.alarms.fetchAll()
        }
        var ios = app.ios.client
        ios.schedule = { [app] ring in
            start.yield()
            for await _ in gate { break }
            try await app.ios.client.schedule(ring)
            steps.withLock { $0.append("schedule") }
        }
        let service = app.service(alarms: alarms, alarmKit: ios)

        // The first sync is stuck on its only ring while a second alarm is saved.
        let now = app.clock.now
        async let first: Void = service.saveAlarm(.sample(upBy: .at(7), rings: [0], turnedOnAt: now))
        for await _ in started { break }
        async let second: Void = service.saveAlarm(.sample(upBy: .at(8), rings: [0], turnedOnAt: now))
        var saves = saved.makeAsyncIterator()
        await saves.next()
        await saves.next()
        for _ in 0 ..< 100 { await Task.yield() }
        open.finish()
        _ = try await (first, second)

        #expect(steps.withLock { $0 } == ["read", "schedule", "read", "schedule"])
        #expect(app.ios.schedules == [.once(.at(7)), .once(.at(8))])
    }

    @Test func manyChangesAtOnceEndUpRight() async throws {
        var ios = app.ios.client
        ios.schedule = { [app] ring in
            await Task.yield()
            try await app.ios.client.schedule(ring)
        }
        let service = app.service(alarmKit: ios)
        let now = app.clock.now
        let alarms = (0 ..< 12).map { Alarm.sample(upBy: .at(6 + $0), turnedOnAt: now) }
        try await withThrowingTaskGroup { group in
            for alarm in alarms {
                group.addTask { try await service.saveAlarm(alarm) }
            }
            for alarm in alarms.suffix(4) {
                group.addTask { try await service.turnOff(alarm.id) }
            }
            try await group.waitForAll()
        }
        let stored = try await app.alarms.fetchAll()
        let wanted = stored.flatMap { $0.systemRings(at: now, calendar: calendar) }
        #expect(Set(app.ios.rings.map(\.id)) == Set(wanted.map(\.id)))
        #expect(app.ios.rings.count == wanted.count)
    }
}
