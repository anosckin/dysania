@testable import Dysania
import Foundation
import Testing

@Suite(.timeLimit(.minutes(1)))
struct AlarmRepositoryTests {
    private let repository = AlarmRepository.live(local: LocalDataSource(stack: CoreDataStack(inMemory: true)))
    private let on = Calendar.dublin.at(3, 9, 22)
    private let quiet = Calendar.dublin.at(3, 10, 7)

    // MARK: - An alarm comes back as it was saved

    @Test(arguments: [.severity(.mild), .severity(.standard), .severity(.severe), .config(id: UUID()), .custom] as [RingPlan])
    func everyPlan(plan: RingPlan) async throws {
        let alarm = Alarm.sample(plan: plan, turnedOnAt: on)
        try await repository.save(alarm)
        #expect(try await repository.fetch(alarm.id) == alarm)
    }

    @Test func withAndWithoutAName() async throws {
        for name in ["", "Gym", "Zürich ✈️ 6:40"] {
            let alarm = Alarm.sample(name: name, turnedOnAt: on)
            try await repository.save(alarm)
            #expect(try await repository.fetch(alarm.id) == alarm)
        }
    }

    @Test func everySetOfDays() async throws {
        let days = [[]] + Weekday.allCases.map { [$0] } + [.everyDay, .workdays, [.saturday, .sunday]] as [Set<Weekday>]
        for weekdays in days {
            let alarm = Alarm.sample(weekdays: weekdays, turnedOnAt: on)
            try await repository.save(alarm)
            #expect(try await repository.fetch(alarm.id) == alarm)
        }
    }

    @Test func everyRingAndDate() async throws {
        let alarms = [
            Alarm.sample(upBy: .at(0), rings: [720, 61, 60, 0], turnedOnAt: on, quietUntil: quiet),
            .sample(upBy: .at(23, 59), rings: [0], turnedOnAt: nil, quietUntil: quiet),
            .sample(rings: [], turnedOnAt: nil)
        ]
        for alarm in alarms {
            try await repository.save(alarm)
            #expect(try await repository.fetch(alarm.id) == alarm)
        }
    }

    @Test func anotherPlanReplacesTheOldOne() async throws {
        let config = UUID()
        var alarm = Alarm.sample(plan: .config(id: config), turnedOnAt: on)
        for plan in [RingPlan.config(id: config), .severity(.severe), .custom, .config(id: config)] {
            alarm.plan = plan
            try await repository.save(alarm)
            #expect(try await repository.fetch(alarm.id)?.plan == plan)
            #expect(try await repository.fetchAllUsingConfig(config).count == (plan == .config(id: config) ? 1 : 0))
        }
    }

    // MARK: - Lists

    @Test func alarmsAreInTheOrderToBeUpBy() async throws {
        let late = Alarm.sample(upBy: .at(9), turnedOnAt: on)
        let early = Alarm.sample(upBy: .at(5, 30), turnedOnAt: nil)
        try await repository.save(late)
        try await repository.save(early)
        #expect(try await repository.fetchAll() == [early, late])
    }

    @Test func onlyTheAlarmsThatUseAConfigAreFound() async throws {
        let config = UUID()
        let late = Alarm.sample(upBy: .at(9), plan: .config(id: config), turnedOnAt: on)
        let early = Alarm.sample(upBy: .at(6), plan: .config(id: config), turnedOnAt: nil)
        for alarm in [late, early, .sample(plan: .config(id: UUID()), turnedOnAt: on), .sample(plan: .custom, turnedOnAt: on)] {
            try await repository.save(alarm)
        }
        #expect(try await repository.fetchAllUsingConfig(config) == [early, late])
        #expect(try await repository.fetchAllUsingConfig(UUID()).isEmpty)
    }

    @Test func theStreamFollowsTheAlarms() async throws {
        let late = Alarm.sample(upBy: .at(9), turnedOnAt: on)
        let early = Alarm.sample(upBy: .at(6), turnedOnAt: on)
        try await repository.save(late)
        var stream = await repository.alarmsStream().makeAsyncIterator()
        #expect(try await stream.next() == [late])
        try await repository.save(early)
        #expect(try await stream.next() == [early, late])
        try await repository.turnOff(late.id)
        #expect(try await stream.next()?.last?.turnedOnAt == nil)
        try await repository.delete(late.id)
        #expect(try await stream.next() == [early])
    }

    // MARK: - Small changes

    @Test func turningOnAlsoEndsTheQuiet() async throws {
        let alarm = Alarm.sample(weekdays: .everyDay, turnedOnAt: nil, quietUntil: quiet)
        try await repository.save(alarm)
        try await repository.turnOn(alarm.id, on)
        #expect(try await repository.fetch(alarm.id) == .sample(id: alarm.id, weekdays: .everyDay, turnedOnAt: on))
    }

    @Test func turningOffAndGoingQuietChangeNothingElse() async throws {
        var alarm = Alarm.sample(weekdays: .everyDay, plan: .severity(.severe), turnedOnAt: on)
        try await repository.save(alarm)
        try await repository.setQuietUntil(quiet, alarm.id)
        alarm.quietUntil = quiet
        #expect(try await repository.fetch(alarm.id) == alarm)
        try await repository.turnOff(alarm.id)
        alarm.turnedOnAt = nil
        #expect(try await repository.fetch(alarm.id) == alarm)
    }

    @Test func changesLeaveOtherAlarmsAlone() async throws {
        let alarm = Alarm.sample(upBy: .at(6), turnedOnAt: on), other = Alarm.sample(turnedOnAt: on)
        try await repository.save(alarm)
        try await repository.save(other)
        try await repository.turnOff(alarm.id)
        try await repository.setQuietUntil(quiet, alarm.id)
        try await repository.delete(alarm.id)
        #expect(try await repository.fetchAll() == [other])
    }
}
