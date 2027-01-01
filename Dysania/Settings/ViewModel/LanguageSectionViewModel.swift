import Foundation
import Observation

/// What picking a language did. It only shows once the app is opened again, unless
/// it's the one the app is in.
struct LanguageChange: Equatable {
    /// `nil` when it follows the device.
    let picked: AppLanguage?
    /// The one the app opens in next.
    let language: AppLanguage
    let needsReopen: Bool

    /// Names what was picked, the way the list does. `deviceName` is iPhone or iPad.
    func title(deviceName: String) -> String {
        if needsReopen { return String(localized: "Reopen Dysania to Change the Language") }
        guard let picked else {
            return String(localized: "Language Changed to Same as \(deviceName)", comment: "The argument is iPhone or iPad.")
        }
        return String(localized: "Language Changed to \(picked.name)")
    }

    var message: String? {
        needsReopen ? String(localized: "It switches to \(language.name) the next time you open it.") : nil
    }
}

/// The language in Settings.
@MainActor @Observable
final class LanguageSectionViewModel {
    /// `nil` while it follows the device.
    private(set) var picked: AppLanguage?
    /// Set every time one is picked, also when it's the one the app is in. Without an
    /// answer, going back to it looks like it didn't take.
    var change: LanguageChange?

    private let languages: LanguageClient

    init(languages: LanguageClient = .live()) {
        self.languages = languages
        picked = languages.chosen()
    }

    func pick(_ language: AppLanguage?) {
        languages.choose(language)
        // Read back and not kept from what was picked, so the screen shows what iOS has.
        picked = languages.chosen()
        let next = languages.next()
        change = LanguageChange(picked: language, language: next, needsReopen: next != languages.shown())
    }
}
