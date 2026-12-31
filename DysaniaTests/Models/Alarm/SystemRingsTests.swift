@testable import Dysania
import Foundation
import Testing

/// Which rings iOS should have. It's Wednesday 10 March in Dublin, unless a test
/// says otherwise.
struct SystemRingsTests {
    private let calendar = Calendar.dublin

    private func schedules(_ alarm: Alarm, at now: Date) -> [SystemRing.Schedule] {
        alarm.systemRings(at: now, calendar: calendar).map(\.schedule)
    }

    // MARK: - One time

    @Test func aOneTimeAlarmRingsAtEachOfItsTimes() {
        let alarm = Alarm.sample(turnedOnAt: calendar.at(3, 9, 22))
        let rings = alarm.systemRings(at: calendar.at(3, 9, 22), calendar: calendar)
        #expect(rings.map(\.schedule) == [.once(.at(6, 50)), .once(.at(6, 55)), .once(.at(7))])
        #expect(rings.map(\.id) == [10, 5, 0].map { SystemRing.id(alarmId: alarm.id, name: "", ring: $0) })
        #expect(rings.allSatisfy { !$0.isDue })
    }

    @Test func timesThatHavePassedWhenItsTurnedOnArentRung() {
        // iOS would take 6:50 as tomorrow's.
        let alarm = Alarm.sample(turnedOnAt: calendar.at(3, 10, 6, 52))
        let rings = alarm.systemRings(at: calendar.at(3, 10, 6, 52), calendar: calendar).filter { !$0.isDue }
        #expect(rings.map(\.schedule) == [.once(.at(6, 55)), .once(.at(7))])
    }

    @Test func aRingIsDueFromItsTimeOn() {
        let alarm = Alarm.sample(turnedOnAt: calendar.at(3, 9, 22))
        func due(_ now: Date) -> [Bool] { alarm.systemRings(at: now, calendar: calendar).map(\.isDue) }
        #expect(due(calendar.at(3, 10, 6, 49, 59)) == [false, false, false])
        #expect(due(calendar.at(3, 10, 6, 50)) == [true, false, false])
        #expect(due(calendar.at(3, 10, 6, 57)) == [true, true, false])
        // The alarm is over, but the last ring may still be on its way.
        #expect(due(calendar.at(3, 10, 7)) == [true, true, true])
    }

    @Test func aRingThatIsHalfAnHourLateIsNotWaitedFor() {
        let alarm = Alarm.sample(turnedOnAt: calendar.at(3, 9, 22))
        #expect(schedules(alarm, at: calendar.at(3, 10, 7, 19, 59)).count == 3)
        #expect(schedules(alarm, at: calendar.at(3, 10, 7, 20)) == [.once(.at(6, 55)), .once(.at(7))])
        #expect(schedules(alarm, at: calendar.at(3, 10, 7, 30)).isEmpty)
        // Not again the next day either.
        #expect(schedules(alarm, at: calendar.at(3, 11, 6)).isEmpty)
    }

    @Test func aOneTimeAlarmCanStartTheEveningBefore() {
        let alarm = Alarm.sample(upBy: .at(0, 5), turnedOnAt: calendar.at(3, 9, 22))
        let rings = alarm.systemRings(at: calendar.at(3, 10, 0), calendar: calendar)
        #expect(rings.map(\.schedule) == [.once(.at(23, 55)), .once(.at(0)), .once(.at(0, 5))])
        #expect(rings.map(\.isDue) == [true, true, false])
    }

    // MARK: - Repeating

    @Test func aRepeatingAlarmRingsOnItsDays() {
        let alarm = Alarm.sample(weekdays: [.monday, .friday], turnedOnAt: calendar.at(3, 9, 22))
        let rings = alarm.systemRings(at: calendar.at(3, 10, 12), calendar: calendar)
        #expect(rings.map(\.schedule) == [
            .weekly(.at(6, 50), [.monday, .friday]), .weekly(.at(6, 55), [.monday, .friday]), .weekly(.at(7), [.monday, .friday])
        ])
        #expect(rings.map(\.id) == [10, 5, 0].map { SystemRing.id(alarmId: alarm.id, name: "", ring: $0) })
        #expect(rings.allSatisfy { !$0.isDue })
    }

    @Test func aRepeatingAlarmAsksForTheSameInTheMiddleOfItsRings() {
        let alarm = Alarm.sample(weekdays: .everyDay, turnedOnAt: calendar.at(3, 1, 12))
        let before = alarm.systemRings(at: calendar.at(3, 9, 12), calendar: calendar)
        for now in [calendar.at(3, 10, 6, 50), calendar.at(3, 10, 6, 57), calendar.at(3, 10, 7), calendar.at(3, 10, 23, 59)] {
            #expect(alarm.systemRings(at: now, calendar: calendar) == before)
        }
    }

    @Test func aRingPastMidnightIsOnTheDayBefore() {
        let alarm = Alarm.sample(
            upBy: .at(0, 5), weekdays: [.sunday, .monday], rings: [10, 5, 0], turnedOnAt: calendar.at(3, 9, 22)
        )
        #expect(schedules(alarm, at: calendar.at(3, 10, 12)) == [
            .weekly(.at(23, 55), [.saturday, .sunday]),
            // Midnight itself already belongs to the new day.
            .weekly(.at(0), [.sunday, .monday]),
            .weekly(.at(0, 5), [.sunday, .monday])
        ])
    }

    // MARK: - After "I'm Up"

    /// "I'm Up" at 6:52, with 6:50 already rung and two rings to go.
    private func quiet(_ weekdays: Set<Weekday>) -> Alarm {
        .sample(weekdays: weekdays, turnedOnAt: calendar.at(3, 1, 12), quietUntil: calendar.at(3, 10, 7))
    }

    @Test func theRestOfTodaysRingsComeBackNextWeek() {
        let alarm = quiet(.everyDay)
        let rings = alarm.systemRings(at: calendar.at(3, 10, 6, 52), calendar: calendar)
        let otherDays = Set.everyDay.subtracting([.wednesday])
        #expect(Set(rings.map(\.schedule)) == [
            .weekly(.at(6, 50), .everyDay),
            .on(calendar.at(3, 17, 6, 55)), .weekly(.at(6, 55), otherDays),
            .on(calendar.at(3, 17, 7)), .weekly(.at(7), otherDays)
        ])
        #expect(Set(rings.map(\.id)).count == rings.count)
    }

    @Test func aWeeklyAlarmHasOnlyTheOnesThatComeBack() {
        let rings = quiet([.wednesday]).systemRings(at: calendar.at(3, 10, 6), calendar: calendar)
        #expect(rings.map(\.schedule) == [
            .on(calendar.at(3, 17, 6, 50)), .on(calendar.at(3, 17, 6, 55)), .on(calendar.at(3, 17, 7))
        ])
    }

    @Test func nothingRingsWhileItsQuietAndEverythingRingsAfter() {
        let alarm = quiet(.everyDay)
        let now = calendar.at(3, 10, 6)
        for ring in alarm.systemRings(at: now, calendar: calendar) {
            switch ring.schedule {
            case let .on(date): #expect(date > calendar.at(3, 10, 7))
            case let .weekly(_, days): #expect(!days.contains(.wednesday))
            case .once: Issue.record("A repeating alarm asked for a single ring")
            }
        }
        // Each ring still has all seven days, one of them on its own.
        let week = alarm.systemRings(at: now, calendar: calendar).reduce(0) { count, ring in
            if case let .weekly(_, days) = ring.schedule { count + days.count } else { count + 1 }
        }
        #expect(week == 3 * 7)
    }

    @Test func aRingTheEveningBeforeComesBackOnItsOwnDay() {
        // Up by 0:05 on Thursday. The first ring is at 23:55 on Wednesday.
        let alarm = Alarm.sample(
            upBy: .at(0, 5), weekdays: [.thursday, .friday], turnedOnAt: calendar.at(3, 1, 12),
            quietUntil: calendar.at(3, 11, 0, 5)
        )
        #expect(Set(schedules(alarm, at: calendar.at(3, 10, 23, 50))) == [
            .on(calendar.at(3, 17, 23, 55)), .weekly(.at(23, 55), [.thursday]),
            .on(calendar.at(3, 18, 0)), .weekly(.at(0), [.friday]),
            .on(calendar.at(3, 18, 0, 5)), .weekly(.at(0, 5), [.friday])
        ])
    }

    @Test func onceTheQuietIsOverItsTheUsualAgain() {
        let quiet = quiet([.wednesday, .friday])
        var usual = quiet
        usual.quietUntil = nil
        #expect(quiet.systemRings(at: calendar.at(3, 10, 7), calendar: calendar)
            == usual.systemRings(at: calendar.at(3, 10, 7), calendar: calendar))
    }

    @Test func aRingAddedAfterTheQuietStillRingsToday() {
        // "I'm Up" at 6:52, and then the alarm was moved to 7:30.
        var alarm = quiet([.wednesday])
        alarm.upBy = .at(7, 30)
        alarm.rings = [40, 30, 0]
        #expect(schedules(alarm, at: calendar.at(3, 10, 6, 45)) == [
            .on(calendar.at(3, 17, 6, 50)), .on(calendar.at(3, 17, 7)), .weekly(.at(7, 30), [.wednesday])
        ])
    }

    // MARK: - Titles

    @Test func theLastRingSaysItsTime() {
        let alarm = Alarm.sample(turnedOnAt: calendar.at(3, 9, 22))
        let titles = alarm.systemRings(at: calendar.at(3, 9, 22), calendar: calendar).map(\.title)
        #expect(titles == ["Be Up by \(alarm.upBy.text)", "Be Up by \(alarm.upBy.text)", "Time to Be Up"])
    }

    @Test func aRingThatComesBackSaysTheSame() {
        let titles = quiet([.wednesday]).systemRings(at: calendar.at(3, 10, 6), calendar: calendar).map(\.title)
        #expect(titles.last == "Time to Be Up")
        #expect(titles.first == "Be Up by \(ClockTime.at(7).text)")
    }

    // MARK: - Ids

    @Test func aRingKeepsItsId() {
        // iOS has rings from earlier versions of the app. With another id they
        // would never be cancelled.
        let id = UUID(uuidString: "6E2B4F3A-0C1D-4E5F-8A9B-0C1D2E3F4A5B")!
        #expect(SystemRing.id(alarmId: id, name: "", ring: 10) == UUID(uuidString: "98A45E6D-E63E-B48B-9076-A3AED1B55240"))
        #expect(SystemRing.id(alarmId: id, name: "", comebackOf: 10) == UUID(uuidString: "FBC80F4D-04DF-C0CD-41E6-608E36E54D2F"))
    }

    @Test func aRingInAnotherLanguageHasAnotherId() {
        // Its title is in the language it was added in, and iOS can't change it.
        let id = UUID()
        #expect(SystemRing.id(alarmId: id, name: "", ring: 10, language: "en") == SystemRing.id(alarmId: id, name: "", ring: 10))
        #expect(SystemRing.id(alarmId: id, name: "", ring: 10, language: "ka") != SystemRing.id(alarmId: id, name: "", ring: 10))
        #expect(SystemRing.id(alarmId: id, name: "", comebackOf: 10, language: "ka") != SystemRing.id(alarmId: id, name: "", comebackOf: 10))
        #expect(SystemRing.id(alarmId: id, name: "", ring: 10, language: "ka") != SystemRing.id(alarmId: id, name: "", ring: 10, language: "es"))
    }

    @Test func aNamedAlarmSaysItsNameOnEachRing() {
        let alarm = Alarm.sample(name: "Gym", turnedOnAt: calendar.at(3, 9, 22))
        let titles = alarm.systemRings(at: calendar.at(3, 9, 22), calendar: calendar).map(\.title)
        #expect(titles == ["Be Up by \(alarm.upBy.text) · Gym", "Be Up by \(alarm.upBy.text) · Gym", "Time to Be Up · Gym"])
    }

    @Test func aRenamedAlarmGetsNewIds() {
        // iOS can't rename a ring it has, so the old ones have to go.
        let id = UUID()
        let ids = ["", "Gym", "Flight", "comeback"].flatMap { name in
            [SystemRing.id(alarmId: id, name: name, ring: 10), SystemRing.id(alarmId: id, name: name, comebackOf: 10)]
        }
        #expect(Set(ids).count == 8)
        let named = Alarm.sample(id: id, name: "Gym", turnedOnAt: calendar.at(3, 9, 22))
        #expect(named.systemRings(at: calendar.at(3, 9, 22), calendar: calendar).map(\.id) == [10, 5, 0].map {
            SystemRing.id(alarmId: id, name: "Gym", ring: $0)
        })
        #expect(named.systemRingIds.contains(SystemRing.id(alarmId: id, name: "Gym", comebackOf: 5)))
    }

    @Test func noTwoRingsShareAnId() {
        let alarms = [UUID(), UUID()]
        let rings = Array(0 ... 60) + [100, 720]
        let ids = alarms.flatMap { alarm in
            rings.flatMap { [SystemRing.id(alarmId: alarm, name: "", ring: $0), SystemRing.id(alarmId: alarm, name: "", comebackOf: $0)] }
        }
        #expect(Set(ids).count == alarms.count * rings.count * 2)
    }

    @Test func everyRingIsOneTheAlarmKnows() {
        let alarms = [quiet(.everyDay), quiet([.wednesday]), .sample(turnedOnAt: calendar.at(3, 9, 22))]
        for alarm in alarms {
            let ids = alarm.systemRings(at: calendar.at(3, 10, 6), calendar: calendar).map(\.id)
            #expect(!ids.isEmpty)
            #expect(Set(ids).isSubset(of: alarm.systemRingIds))
        }
    }
}
