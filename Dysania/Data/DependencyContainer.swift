import Foundation

/// Holds services: work that belongs to the app rather than to one screen.
/// iOS keeps its own copy of every ring, and it has to match what's stored
/// whichever screen made the change.
///
/// Services are actors (not @MainActor) so their work stays off the main thread.
final class DependencyContainer: Sendable {
    static let shared = DependencyContainer()

    let alarms: AlarmServiceProtocol

    init(alarms: AlarmServiceProtocol = AlarmService()) {
        self.alarms = alarms
    }
}
