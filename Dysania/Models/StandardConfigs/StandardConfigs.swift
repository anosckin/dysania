import Foundation

/// Which of the built-in rings are still offered. They aren't rows like the user's own
/// configs, so their names follow the app's language and their rings can't drift.
struct StandardConfigs: Hashable, Sendable {
    var removed: Set<Severity>
    /// What was picked for new alarms. It can be gone since, so read `newAlarmPlan`.
    var pickedForNewAlarms: RingPlan = .severity(.standard)

    /// In the order they're offered in.
    var kept: [Severity] {
        Severity.allCases.filter { !removed.contains($0) }
    }

    /// What a new alarm starts with. Standard when what was picked is gone.
    func newAlarmPlan(among configs: [RingConfig]) -> RingPlan {
        switch pickedForNewAlarms {
        case let .severity(severity) where !removed.contains(severity): pickedForNewAlarms
        case let .config(id) where configs.contains { $0.id == id }: pickedForNewAlarms
        default: .severity(.standard)
        }
    }
}
