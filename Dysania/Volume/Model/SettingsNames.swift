import Foundation

/// What Apple's Settings app calls things, in the language the device is in. That
/// isn't always the app's: Dysania can be in Spanish on an iPhone that's in English,
/// and there Settings says "Sounds & Haptics".
struct SettingsNames: Equatable, Sendable {
    let app: String
    /// The page with the volume on it.
    let sounds: String
    let alarmsAndTimers: String
    let matchRingtoneVolume: String

    init(language: AppLanguage, isPad: Bool, bundle: Bundle = .main) {
        // The app's strings in that language, whichever one the app opened in.
        let strings = bundle.url(forResource: language.rawValue, withExtension: "lproj").flatMap(Bundle.init(url:)) ?? bundle
        // Under a key of its own, because Dysania's own Settings is named differently.
        app = String(localized: "Settings app", defaultValue: "Settings", bundle: strings)
        // iPads have no haptics, so Settings leaves them out of the name there.
        sounds = isPad ? String(localized: "Sounds", bundle: strings) : String(localized: "Sounds & Haptics", bundle: strings)
        alarmsAndTimers = String(localized: "Alarms and Timers", bundle: strings)
        matchRingtoneVolume = String(localized: "Match Ringtone Volume", bundle: strings)
    }
}
