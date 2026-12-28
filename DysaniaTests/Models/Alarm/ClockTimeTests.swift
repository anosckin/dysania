@testable import Dysania
import Foundation
import Testing

struct ClockTimeTests {
    @Test(arguments: [
        (0, 0, 0), (90, 1, 30), (1439, 23, 59),
        // Around midnight, in both directions.
        (1440, 0, 0), (1450, 0, 10), (-10, 23, 50), (-1440, 0, 0), (-1450, 23, 50)
    ])
    func minutesWrapAroundMidnight(minutes: Int, hour: Int, minute: Int) {
        let time = ClockTime(minutesAfterMidnight: minutes)
        #expect(time.hour == hour)
        #expect(time.minute == minute)
        #expect(time == .at(hour, minute))
    }

    @Test func earlierGoesBackPastMidnight() {
        #expect(ClockTime.at(7).earlier(by: 0) == .at(7))
        #expect(ClockTime.at(7).earlier(by: 45) == .at(6, 15))
        #expect(ClockTime.at(0, 5).earlier(by: 10) == .at(23, 55))
        #expect(ClockTime.at(7).earlier(by: 720) == .at(19))
    }

    @Test func minutesBeforeGoesBackPastMidnightToo() {
        #expect(ClockTime.at(6, 15).minutes(before: .at(7)) == 45)
        #expect(ClockTime.at(7).minutes(before: .at(7)) == 0)
        #expect(ClockTime.at(23, 55).minutes(before: .at(0, 5)) == 10)
        // A minute after is nearly a whole day before.
        #expect(ClockTime.at(7, 1).minutes(before: .at(7)) == 1439)
    }

    @Test func aPickerGetsAndGivesBackEveryTime() {
        for minutes in 0 ..< 24 * 60 {
            let time = ClockTime(minutesAfterMidnight: minutes)
            var picked = ClockTime.at(12)
            picked.date = time.date
            #expect(picked == time)
        }
    }

    @Test func onlyTheTimeOfAPickedDateCounts() {
        var picked = ClockTime.at(12)
        picked.date = Calendar.current.date(from: DateComponents(year: 2027, month: 6, day: 15, hour: 6, minute: 20, second: 59))!
        #expect(picked == .at(6, 20))
    }

    /// Otherwise 1:30 can turn into 2:30, on the day it's skipped.
    @Test func aPickerIsNeverOnADayTheClocksChange() {
        let date = ClockTime.at(12).date
        #expect(!Calendar.current.isDateInToday(date))
        for zone in TimeZone.knownTimeZoneIdentifiers.compactMap({ TimeZone(identifier: $0) }) {
            let offsets = stride(from: -36.0, through: 36, by: 0.5).map { zone.secondsFromGMT(for: date + $0 * 3600) }
            #expect(Set(offsets).count == 1, "\(zone.identifier) changes its clocks")
        }
    }

    @Test func everyTimeReadsDifferently() {
        let texts = (0 ..< 24 * 60).map { ClockTime(minutesAfterMidnight: $0).text }
        #expect(Set(texts).count == 24 * 60)
    }
}
