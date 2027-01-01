import Foundation
import Observation

/// What the volume steps call things. That follows the device and not the app,
/// because the steps are done in Apple's Settings.
@MainActor @Observable
final class VolumeHelpViewModel {
    let isPad: Bool
    let names: SettingsNames

    init(isPad: Bool, languages: LanguageClient = .live()) {
        self.isPad = isPad
        names = SettingsNames(language: languages.device(), isPad: isPad)
    }

    var deviceName: String {
        isPad ? "iPad" : "iPhone"
    }
}
