import Foundation

/// Holds services: work that belongs to the app rather than to one screen.
/// iOS keeps its own copy of every ring, and it has to match what's stored
/// whichever screen made the change.
///
/// Behind each service is one actor (not @MainActor), so the work stays off the
/// main thread.
final class DependencyContainer: Sendable {
    static let shared = DependencyContainer()

    let alarms: AlarmService
    let configs: ConfigService
    let puzzles: PuzzleService

    init(alarms: AlarmService = .live(), configs: ConfigService? = nil, puzzles: PuzzleService = .live()) {
        self.alarms = alarms
        // The same alarm service, so there's only one that changes what iOS has.
        self.configs = configs ?? .live(alarms: alarms)
        self.puzzles = puzzles
    }
}
