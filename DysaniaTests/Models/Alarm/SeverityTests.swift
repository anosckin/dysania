@testable import Dysania
import Foundation
import Testing

struct SeverityTests {
    @Test(arguments: Severity.allCases)
    func theLastRingIsWhenYouHaveToBeUp(severity: Severity) {
        #expect(severity.rings.last == 0)
        #expect(severity.rings == severity.rings.sorted(by: >))
    }

    /// Closer together, iOS has been seen ringing late.
    @Test(arguments: Severity.allCases)
    func ringsAreAtLeastFiveMinutesApart(severity: Severity) {
        for (earlier, later) in zip(severity.rings, severity.rings.dropFirst()) {
            #expect(earlier - later >= 5)
        }
    }

    @Test func harderRingsMore() {
        for (easier, harder) in [(Severity.mild, Severity.standard), (.standard, .severe)] {
            #expect(harder.rings.count > easier.rings.count)
        }
    }

    /// Longer than that drags waking up out.
    @Test(arguments: Severity.allCases)
    func noneTakesOverHalfAnHour(severity: Severity) {
        #expect(severity.rings[0] <= 30)
    }

    /// Or alarms that have the old ones would never be told apart from ones set by hand.
    @Test(arguments: Severity.allCases)
    func theOldRingsAreNotTodays(severity: Severity) {
        #expect(!severity.formerRings.contains(severity.rings))
    }

    /// They're in people's databases.
    @Test func theSavedNamesStayTheSame() {
        #expect(Severity.allCases.map(\.rawValue) == ["moderate", "mild", "severe"])
    }
}
