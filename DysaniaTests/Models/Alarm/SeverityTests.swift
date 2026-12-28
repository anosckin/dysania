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

    @Test func harderStartsEarlierAndRingsMore() {
        for (easier, harder) in [(Severity.mild, Severity.moderate), (.moderate, .severe)] {
            #expect(harder.rings[0] > easier.rings[0])
            #expect(harder.rings.count > easier.rings.count)
        }
    }

    /// They're in people's databases.
    @Test func theSavedNamesStayTheSame() {
        #expect(Severity.allCases.map(\.rawValue) == ["mild", "moderate", "severe"])
    }
}
