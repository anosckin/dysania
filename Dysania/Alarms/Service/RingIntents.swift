import AppIntents
import Foundation

/// Runs after iOS stops a ring. The rest of the rings still come. It's also a
/// chance to bring back the ones that "I'm Up" kept quiet, without opening the app.
struct RingStoppedIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        try await DependencyContainer.shared.alarms.stopRinging()
        return .result()
    }
}

/// The "I'm Up" button on the alert. It opens the app on the problems and doesn't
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
