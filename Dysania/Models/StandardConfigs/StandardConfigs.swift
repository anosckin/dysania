import Foundation

/// Which of the built-in rings are still offered. They aren't rows like the user's own
/// configs, so their names follow the app's language and their rings can't drift.
struct StandardConfigs: Hashable, Sendable {
    var removed: Set<Severity>

    /// In the order they're offered in.
    var kept: [Severity] {
        Severity.allCases.filter { !removed.contains($0) }
    }
}
