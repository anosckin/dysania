import AppIntents
import Foundation

/// Runs after iOS stops a ring. The rest of the rings still come, so it opens the app on
/// the puzzles that end them. After the last one there's nothing to end, and it stays closed.
struct RingStoppedIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop"
    static let isDiscoverable = false
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    func perform() async throws -> some IntentResult {
        let alarms = DependencyContainer.shared.alarms
        var failure: Error?
        do {
            // Also brings back the rings that "I'm Up" kept quiet, so it can't wait for the app.
            try await alarms.stopRinging()
        } catch {
            // Not the end of it: the puzzles are what stops the rest.
            failure = error
        }
        guard try await alarms.hasRingsLeft() else {
            if let failure { throw failure }
            return .result()
        }
        do {
            try await continueInForeground(alwaysConfirm: false)
        } catch {
            // iOS didn't open the app, like when it stays locked. The ring is off either way.
            return .result()
        }
        try await alarms.answerRing()
        return .result()
    }
}

/// The "I'm Up" button on the alert. It opens the app on the puzzles and doesn't
/// cancel the other rings by itself, so nobody turns off a whole morning half asleep.
struct OpenWakeUpIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "I'm Up"
    static let isDiscoverable = false
    static let supportedModes: IntentModes = .foreground

    func perform() async throws -> some IntentResult {
        try await DependencyContainer.shared.alarms.answerRing()
        return .result()
    }
}
