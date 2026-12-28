@testable import Dysania
import Foundation
import Testing

struct RingSetupTests {
    @Test func itStartsInMinutesWhenTheyReachFarEnough() {
        #expect(RingSetup([60, 30, 0]).mode == .minutes)
        #expect(RingSetup([61, 0]).mode == .times)
        #expect(RingSetup([]).mode == .minutes)
    }

    @Test func itStartsWithTheWheelClosed() {
        let setup = RingSetup([10, 0])
        #expect(setup.openRing == nil)
        #expect(!setup.isAdding)
        #expect(setup.rings.minutesBefore == [10, 0])
    }

    @Test func theWheelIsForANewRingOrOneInTheList() {
        var setup = RingSetup([10, 0])
        setup.openRing = setup.rings[0]
        #expect(!setup.isAdding)
        setup.openRing?.minutesBefore = 25
        #expect(!setup.isAdding)
        #expect(setup.rings.minutesBefore == [10, 0])
        setup.openRing = DraftRing(minutesBefore: 10)
        #expect(setup.isAdding)
    }

    @Test func changingHowRingsAreSetClosesTheWheel() {
        var setup = RingSetup([10, 0])
        setup.openRing = setup.rings[0]
        setup.mode = .minutes
        #expect(setup.openRing != nil)
        setup.mode = .times
        #expect(setup.openRing == nil)
        #expect(setup.rings.minutesBefore == [10, 0])
    }

    @Test func clockTimesReachAsFarAsARingCan() {
        #expect(RingMode.minutes.limit == 60)
        #expect(!DraftRing(minutesBefore: RingMode.times.limit).isTooLate)
        #expect(DraftRing(minutesBefore: RingMode.times.limit + 1).isTooLate)
        #expect(Set(RingMode.allCases.map(\.name)).count == 2)
    }
}
