@testable import Dysania
import Foundation
import Testing

@MainActor
struct VolumeHelpViewModelTests {
    /// Dysania can be in English on an iPhone that's in Spanish. Settings is in Spanish there.
    @Test func theNamesFollowTheDeviceAndNotTheApp() {
        let languages = FakeLanguages(chosen: .english, shown: .english, device: .spanish)
        let viewModel = VolumeHelpViewModel(isPad: false, languages: languages.client)
        #expect(viewModel.names == SettingsNames(language: .spanish, isPad: false))
        #expect(viewModel.deviceName == "iPhone")
    }

    @Test func anIPadIsCalledOne() {
        let viewModel = VolumeHelpViewModel(isPad: true, languages: FakeLanguages().client)
        #expect(viewModel.names == SettingsNames(language: .english, isPad: true))
        #expect(viewModel.deviceName == "iPad")
    }
}
