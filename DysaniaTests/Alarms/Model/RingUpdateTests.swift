@testable import Dysania
import Foundation
import Testing

struct RingUpdateTests {
    private let config = RingConfig(id: UUID(), name: "No Excuses", rings: [20, 0])

    @Test func alarmsThatHaveTheirConfigsRingsAreUpToDate() {
        let alarms = [
            Alarm.sample(plan: .severity(.standard), rings: Severity.standard.rings, turnedOnAt: nil),
            .sample(plan: .config(id: config.id), rings: [20, 0], turnedOnAt: nil),
            // Set by hand, so there's nothing to be behind on.
            .sample(plan: .custom, rings: [45, 0], turnedOnAt: nil)
        ]
        #expect(alarms.ringUpdates(configs: [config]).isEmpty)
    }

    @Test func thereIsOneForEachConfigThatChanged() {
        let alarms = [
            Alarm.sample(plan: .config(id: config.id), rings: [30, 0], turnedOnAt: nil),
            .sample(plan: .severity(.standard), rings: [30, 20, 10, 0], turnedOnAt: nil),
            .sample(plan: .severity(.standard), rings: [30, 20, 10, 0], turnedOnAt: nil),
            .sample(plan: .severity(.standard), rings: Severity.standard.rings, turnedOnAt: nil)
        ]
        #expect(alarms.ringUpdates(configs: [config]) == [
            RingUpdate(plan: .severity(.standard), name: "Standard", rings: [15, 10, 5, 0], formerRings: [30, 20, 10, 0], alarmCount: 2),
            RingUpdate(plan: .config(id: config.id), name: "No Excuses", rings: [20, 0], formerRings: [30, 0], alarmCount: 1)
        ])
    }

    @Test func alarmsThatDisagreeHaveNoFormerRings() {
        let alarms = [
            Alarm.sample(plan: .severity(.standard), rings: [30, 20, 10, 0], turnedOnAt: nil),
            .sample(plan: .severity(.standard), rings: [30, 20, 10, 5, 0], turnedOnAt: nil)
        ]
        #expect(alarms.ringUpdates(configs: []).map(\.formerRings) == [nil])
    }

    /// Its alarms are nobody's to follow.
    @Test func aConfigThatIsGoneHasNone() {
        let alarms = [Alarm.sample(plan: .config(id: config.id), rings: [30, 0], turnedOnAt: nil)]
        #expect(alarms.ringUpdates(configs: []).isEmpty)
    }

    @Test func theQuestionSaysWhatChangedAndForHowMany() {
        let one = RingUpdate(plan: .severity(.standard), name: "Standard", rings: [10, 5, 0], formerRings: [15, 10, 5, 0], alarmCount: 1)
        #expect(one.title == "Standard Has Changed")
        #expect(one.message == "It now rings 10, 5, and 0 minutes before. It was 15, 10, 5, and 0.")
        #expect(one.updateTitle == "Update the Alarm" && one.keepTitle == "Keep Its Rings")
        let five = RingUpdate(plan: .severity(.standard), name: "Standard", rings: [10, 5, 0], formerRings: nil, alarmCount: 5)
        #expect(five.message == "It now rings 10, 5, and 0 minutes before.")
        #expect(five.updateTitle == "Update 5 Alarms" && five.keepTitle == "Keep Their Rings")
    }
}
