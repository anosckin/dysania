import AlarmKit
@testable import Dysania
import Foundation
import Testing

/// iOS hands back what it was asked for, and the app compares the two.
struct AlarmKitScheduleTests {
    private typealias SystemSchedule = AlarmKit.Alarm.Schedule

    @Test(arguments: [
        .once(.at(0)), .once(.at(6, 50)), .once(.at(23, 59)),
        .weekly(.at(7), .everyDay), .weekly(.at(0), .workdays), .weekly(.at(23, 55), [.saturday]),
        .on(Calendar.dublin.at(3, 17, 6, 50)), .on(Calendar.tokyo.at(10, 31, 1, 30))
    ] as [SystemRing.Schedule])
    func aScheduleComesBackAsItWas(schedule: SystemRing.Schedule) {
        #expect(SystemRing.Schedule(schedule.systemSchedule) == schedule)
    }

    @Test func aOneTimeRingIsATimeWithoutADay() {
        #expect(SystemRing.Schedule.once(.at(6, 50)).systemSchedule
            == .relative(.init(time: .init(hour: 6, minute: 50), repeats: .never)))
    }

    @Test func aRingThatComesBackIsADate() {
        let date = Calendar.dublin.at(3, 17, 6, 50)
        #expect(SystemRing.Schedule.on(date).systemSchedule == .fixed(date))
    }

    @Test func theOrderOfTheDaysDoesntMatter() {
        let time = SystemSchedule.Relative.Time(hour: 7, minute: 0)
        let orders: [[Locale.Weekday]] = [[.monday, .wednesday, .sunday], [.sunday, .monday, .wednesday], [.wednesday, .sunday, .monday]]
        for days in orders {
            #expect(SystemRing.Schedule(.relative(.init(time: time, repeats: .weekly(days)))) == .weekly(.at(7), [.sunday, .monday, .wednesday]))
        }
    }

    @Test(arguments: [
        (.sunday, .sunday), (.monday, .monday), (.tuesday, .tuesday), (.wednesday, .wednesday),
        (.thursday, .thursday), (.friday, .friday), (.saturday, .saturday)
    ] as [(Weekday, Locale.Weekday)])
    func aDayIsTheSameDayInIOS(day: Weekday, systemDay: Locale.Weekday) {
        let time = SystemSchedule.Relative.Time(hour: 7, minute: 0)
        #expect(SystemRing.Schedule.weekly(.at(7), [day]).systemSchedule
            == .relative(.init(time: time, repeats: .weekly([systemDay]))))
    }
}
