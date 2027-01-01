@testable import Dysania
import Foundation
import Testing

/// The names in the volume steps follow the device, not the app.
struct SettingsNamesTests {
    @Test func inEnglishTheyAreAsIOSHasThem() {
        let names = SettingsNames(language: .english, isPad: false)
        #expect(names.app == "Settings")
        #expect(names.sounds == "Sounds & Haptics")
        #expect(names.alarmsAndTimers == "Alarms and Timers")
        #expect(names.matchRingtoneVolume == "Match Ringtone Volume")
    }

    @Test func inSpanishTheyAreSpanishWhateverTheAppIsIn() {
        let names = SettingsNames(language: .spanish, isPad: false)
        #expect(names.app == "Ajustes")
        #expect(names.sounds == "Sonidos y vibraciones")
        #expect(names.alarmsAndTimers == "Alarmas y temporizadores")
        #expect(names.matchRingtoneVolume == "Igualar volumen del tono")
    }

    /// iPads have no haptics.
    @Test func anIPadLeavesOutTheHaptics() {
        #expect(SettingsNames(language: .english, isPad: true).sounds == "Sounds")
        #expect(SettingsNames(language: .spanish, isPad: true).sounds == "Sonidos")
    }

    /// The simulator is in English, and the app's own choice doesn't change that.
    @Test func theDeviceLanguageIsNotTheAppsChoice() {
        let languages = LanguageClient.live()
        let before = languages.chosen()
        defer { languages.choose(before) }
        languages.choose(.spanish)
        #expect(languages.chosen() == .spanish)
        #expect(languages.device() == .english)
    }

    @Test func iOSIsNotInGeorgian() {
        #expect(AppLanguage.allCases.filter(\.isInIOS) == [.english, .spanish])
    }
}
