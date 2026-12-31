import Foundation

/// The language iOS opens the app in. iOS picks it before any of the app's code runs,
/// so a change only shows the next time the app is opened.
struct LanguageClient: Sendable {
    /// `nil` while it follows the device.
    var chosen: @Sendable () -> AppLanguage?
    var choose: @Sendable (AppLanguage?) -> Void
    /// What the app is in now.
    var shown: @Sendable () -> AppLanguage
    /// What it will be in the next time it's opened.
    var next: @Sendable () -> AppLanguage
}

extension LanguageClient {
    /// Where iOS looks for an app's own language. Its Settings app writes here too.
    private static let key = "AppleLanguages"

    static func live() -> Self {
        Self(
            chosen: {
                // Only the app's own list. Without one, `UserDefaults` answers with the device's.
                let own = Bundle.main.bundleIdentifier.flatMap(UserDefaults.standard.persistentDomain)
                return (own?[key] as? [String])?.first.flatMap(AppLanguage.init(code:))
            },
            choose: { language in
                if let language {
                    UserDefaults.standard.set([language.rawValue], forKey: key)
                } else {
                    UserDefaults.standard.removeObject(forKey: key)
                }
            },
            shown: {
                language(for: Bundle.main.preferredLocalizations)
            },
            next: {
                let wanted = UserDefaults.standard.stringArray(forKey: key) ?? []
                return language(for: Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: wanted))
            }
        )
    }

    private static func language(for codes: [String]) -> AppLanguage {
        codes.lazy.compactMap(AppLanguage.init(code:)).first ?? .english
    }
}
