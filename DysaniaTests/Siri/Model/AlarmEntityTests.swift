@testable import Dysania
import Foundation
import Testing

/// An alarm the way Siri gets it back. It's 5:00 on Wednesday 10 March in Dublin.
struct AlarmEntityTests {
    private let calendar = Calendar.dublin
    private let now = Calendar.dublin.at(3, 10, 5)

    @Test func anAlarmThatRingsOnce() {
        let alarm = Alarm.sample(upBy: .at(7, 30), turnedOnAt: now)
        let entity = AlarmEntity(alarm, now: now, calendar: calendar)
        #expect(entity.id == alarm.id)
        #expect(entity.time == DateComponents(hour: 7, minute: 30))
        #expect(entity.isEnabled)
        #expect(entity.label == nil)
        #expect(entity.recurrenceDays == nil)
        #expect(!entity.canSnooze)
        #expect(entity.triggerState == .none)
    }

    @Test func aRepeatingOneWithAName() {
        let alarm = Alarm.sample(name: "Gym", weekdays: [.sunday, .monday], turnedOnAt: nil)
        let entity = AlarmEntity(alarm, now: now, calendar: calendar)
        #expect(!entity.isEnabled)
        #expect(entity.label == "Gym")
        #expect(entity.recurrenceDays?.frequency == .weekly)
        // In the calendar's order, where the week starts on Monday.
        #expect(entity.recurrenceDays?.weekdays == [.every(.monday), .every(.sunday)])
    }

    /// The same days come back when Siri hands them over again.
    @Test(arguments: [Set.everyDay, .workdays, [.saturday]] as [Set<Weekday>])
    func theDaysSurviveTheTrip(weekdays: Set<Weekday>) throws {
        let entity = AlarmEntity(.sample(weekdays: weekdays, turnedOnAt: now), now: now, calendar: calendar)
        let request = try AlarmRequest(time: entity.time, label: entity.label, recurrence: entity.recurrenceDays, now: now, calendar: calendar)
        #expect(request.weekdays == weekdays)
    }

    @Test func oneThatHasStartedIsRinging() {
        // On since yesterday, and its first ring was at 4:50.
        let alarm = Alarm.sample(upBy: .at(5, 30), rings: [40, 0], turnedOnAt: calendar.at(3, 9, 22))
        #expect(AlarmEntity(alarm, now: now, calendar: calendar).triggerState == .firing)
    }
}
