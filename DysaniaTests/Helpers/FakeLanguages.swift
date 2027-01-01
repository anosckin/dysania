@testable import Dysania
import Foundation
import Synchronization

/// An app that opened in one language, on a device in another or the same.
final class FakeLanguages: Sendable {
    private let chosen: Mutex<AppLanguage?>
    private let shown: AppLanguage
    private let device: AppLanguage

    init(chosen: AppLanguage? = nil, shown: AppLanguage = .english, device: AppLanguage = .english) {
        self.chosen = Mutex(chosen)
        self.shown = shown
        self.device = device
    }

    var client: LanguageClient {
        LanguageClient(
            chosen: { self.chosen.withLock { $0 } },
            choose: { language in self.chosen.withLock { $0 = language } },
            shown: { self.shown },
            next: { self.chosen.withLock { $0 } ?? self.device },
            device: { self.device }
        )
    }
}
