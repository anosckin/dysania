@testable import Dysania
import Foundation
import Testing

struct DraftRingTests {
    // MARK: - Too late

    @Test func moreThanTwelveHoursBeforeIsTakenAsAfter() {
        #expect(!DraftRing(minutesBefore: 0).isTooLate)
        #expect(!DraftRing(minutesBefore: 720).isTooLate)
        #expect(DraftRing(minutesBefore: 721).isTooLate)
        // 7:10 for an alarm at 7:00.
        #expect(DraftRing(minutesBefore: ClockTime.at(7, 10).minutes(before: .at(7))).isTooLate)
    }

    @Test func theTextSaysWhereTheRingIs() {
        #expect(DraftRing(minutesBefore: 0).leadText == "When you have to be up")
        #expect(DraftRing(minutesBefore: 1430).leadText == "After you have to be up")
        #expect(DraftRing(minutesBefore: 720).leadText.hasSuffix("before"))
    }

    @Test func aFullHourIsStillSixtyMinutes() {
        #expect(DraftRing(minutesBefore: 5).leadText.contains(5.formatted()))
        #expect(DraftRing(minutesBefore: 60).leadText.contains(60.formatted()))
        let longer = DraftRing(minutesBefore: 65).leadText
        #expect(longer.contains(1.formatted()) && longer.contains(5.formatted()) && !longer.contains(65.formatted()))
    }

    // MARK: - Adding and changing

    @Test func aNewRingGoesInItsPlace() {
        var rings = [DraftRing]([30, 10, 0])
        rings.put(DraftRing(minutesBefore: 20))
        rings.put(DraftRing(minutesBefore: 45))
        #expect(rings.minutesBefore == [45, 30, 20, 10, 0])
    }

    @Test func aChangedRingMovesAndIsStillTheSame() {
        var rings = [DraftRing]([30, 10, 0])
        let ids = rings.map(\.id)
        var changed = rings[0]
        changed.minutesBefore = 5
        rings.put(changed)
        #expect(rings.minutesBefore == [10, 5, 0])
        #expect(rings.map(\.id) == [ids[1], ids[0], ids[2]])
    }

    @Test func twoRingsAreNeverAtTheSameTime() {
        var rings = [DraftRing]([30, 10, 0])
        let new = DraftRing(minutesBefore: 10)
        rings.put(new)
        #expect(rings.minutesBefore == [30, 10, 0])
        #expect(rings[1].id == new.id)

        var changed = rings[0]
        changed.minutesBefore = 0
        rings.put(changed)
        #expect(rings.minutesBefore == [10, 0])
    }

    @Test func aRingCanBePutBackAsItWas() {
        var rings = [DraftRing]([30, 10, 0])
        let before = rings
        rings.put(rings[1])
        #expect(rings == before)
    }

    // MARK: - The ring at the time to be up by

    @Test func theRingAtTheTimeToBeUpByCantBeRemoved() {
        var rings = [DraftRing]([30, 10, 0])
        rings.remove(rings[2])
        #expect(rings.minutesBefore == [30, 10, 0])
        rings.remove(rings[0])
        rings.remove(rings[0])
        #expect(rings.minutesBefore == [0])
    }

    @Test func ringsWithoutItGetIt() {
        var rings = [DraftRing]([30, 10])
        rings.addUpBy()
        #expect(rings.minutesBefore == [30, 10, 0])
        let before = rings
        rings.addUpBy()
        #expect(rings == before)
    }

    // MARK: - What a new ring starts at

    @Test(arguments: [
        ([], 60, 0),
        ([0], 60, 10),
        ([30, 10, 0], 60, 40),
        ([50], 60, 60),
        // Any further back than the wheel goes, it's the earliest that is free.
        ([55, 0], 60, 60),
        ([60, 0], 60, 55),
        ([60, 55, 50], 60, 45),
        ([90, 0], 60, 60),
        ([90, 0], 720, 100),
        ([715], 720, 720),
        ([720], 720, 715)
    ] as [([Int], Int, Int)])
    func aNewRingIsABitBeforeTheFirst(rings: [Int], limit: Int, next: Int) {
        #expect([DraftRing](rings).next(atMost: limit).minutesBefore == next)
    }

    @Test func aNewRingFitsOnTheWheelEvenWhenItsFull() {
        let full = [DraftRing](Array(stride(from: 60, through: 0, by: -5)))
        #expect((0 ... 60).contains(full.next(atMost: 60).minutesBefore))
    }
}
