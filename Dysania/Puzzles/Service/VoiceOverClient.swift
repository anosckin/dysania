import UIKit

/// VoiceOver reads the screen aloud for people who can't see it, or not well.
struct VoiceOverClient: Sendable {
    var isOn: @Sendable () async -> Bool
    /// Every time it's turned on or off.
    var changes: @Sendable () -> AsyncStream<Bool>
}

extension VoiceOverClient {
    static func live() -> Self {
        Self(
            isOn: { await MainActor.run { UIAccessibility.isVoiceOverRunning } },
            changes: {
                AsyncStream { continuation in
                    let task = Task { @MainActor in
                        let changes = NotificationCenter.default
                            .notifications(named: UIAccessibility.voiceOverStatusDidChangeNotification)
                            .map { _ in }
                        for await _ in changes { continuation.yield(UIAccessibility.isVoiceOverRunning) }
                    }
                    continuation.onTermination = { _ in task.cancel() }
                }
            }
        )
    }
}
