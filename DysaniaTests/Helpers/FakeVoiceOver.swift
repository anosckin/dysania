@testable import Dysania
import Foundation
import Synchronization

/// VoiceOver that a test turns on and off.
final class FakeVoiceOver: Sendable {
    private let isOn: Mutex<Bool>
    private let changes = AsyncStream<Bool>.makeStream()

    init(isOn: Bool = false) {
        self.isOn = Mutex(isOn)
    }

    var client: VoiceOverClient {
        VoiceOverClient(isOn: { self.isOn.withLock { $0 } }, changes: { self.changes.stream })
    }

    func turn(on isOn: Bool) {
        self.isOn.withLock { $0 = isOn }
        changes.continuation.yield(isOn)
    }
}
