import Foundation

/// A language Dysania is written in. The raw values are the codes iOS uses.
enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case english = "en"
    case georgian = "ka"
    case spanish = "es"

    var id: Self {
        self
    }

    /// In the language itself, so it can be found by someone who can't read the one that's on.
    var name: String {
        switch self {
        case .english: "English"
        case .georgian: "ქართული"
        case .spanish: "Español"
        }
    }

    /// iOS itself isn't in every language Dysania is. Where it isn't, Apple's apps keep
    /// the names they have in another one.
    var isInIOS: Bool {
        self != .georgian
    }

    /// From a code with or without a region, like "es-MX".
    init?(code: String) {
        self.init(rawValue: Locale.Language(identifier: code).languageCode?.identifier ?? code)
    }
}
