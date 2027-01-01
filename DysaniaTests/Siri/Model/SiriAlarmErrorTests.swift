@testable import Dysania
import Foundation
import Testing

/// What Siri says when an alarm wasn't added, or may not ring.
struct SiriAlarmErrorTests {
    private func text(_ error: SiriAlarmError) -> String {
        String(localized: error.localizedStringResource)
    }

    @Test func aRequestThatCantBeAnAlarmSaysWhy() {
        #expect(SiriAlarmError(.noTime) == .noTime)
        #expect(SiriAlarmError(.repeatsAnotherWay) == .repeatsAnotherWay)
        #expect(SiriAlarmError(.notTheNextTime(.at(7))) == .notTheNextTime(.at(7)))
        #expect(text(.repeatsAnotherWay) == "Dysania only repeats on days of the week. Try again with those.")
    }

    @Test func aFailedSaveSaysWhetherItIsInTheList() {
        #expect(SiriAlarmError(.notSaved, upBy: .at(7)) == .notSaved)
        #expect(SiriAlarmError(.active, upBy: .at(7)) == .notSaved)
        #expect(SiriAlarmError(.tooManyRings, upBy: .at(7)) == .tooManyRings(.at(7)))
        #expect(SiriAlarmError(.notScheduled, upBy: .at(7)) == .notScheduled(.at(7)))
        #expect(text(.notSaved) == "Dysania couldn't add it, so it won't ring. Try again.")
        #expect(text(.notScheduled(.at(7))).hasSuffix("is saved, but it may not ring. Open Dysania and save it again."))
    }
}
