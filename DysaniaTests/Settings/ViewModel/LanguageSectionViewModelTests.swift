@testable import Dysania
import Foundation
import Testing

@MainActor
struct LanguageSectionViewModelTests {
    private func section(_ languages: FakeLanguages = FakeLanguages()) -> LanguageSectionViewModel {
        LanguageSectionViewModel(languages: languages.client)
    }

    @Test func itShowsTheLanguageThatWasPicked() {
        let section = section(FakeLanguages(chosen: .spanish, shown: .spanish))
        #expect(section.picked == .spanish)
        #expect(section.change == nil)
    }

    @Test func aNewLanguageNeedsTheAppReopened() {
        let section = section()
        #expect(section.picked == nil)
        section.pick(.georgian)
        #expect(section.picked == .georgian)
        #expect(section.change == LanguageChange(picked: .georgian, language: .georgian, needsReopen: true))
        #expect(section.change?.title(deviceName: "iPhone") == "Reopen Dysania to Change the Language")
        #expect(section.change?.message?.contains("ქართული") == true)
        // Back to the one it's in. It still says so, or it looks like nothing happened.
        section.pick(.english)
        #expect(section.picked == .english)
        #expect(section.change == LanguageChange(picked: .english, language: .english, needsReopen: false))
        #expect(section.change?.title(deviceName: "iPhone") == "Language Changed to English")
        #expect(section.change?.message == nil)
        // Named the way the list names it, not by the language the device happens to be in.
        section.pick(nil)
        #expect(section.change == LanguageChange(picked: nil, language: .english, needsReopen: false))
        #expect(section.change?.title(deviceName: "iPad") == "Language Changed to Same as iPad")
    }

    @Test func followingTheDeviceNeedsTheAppReopenedWhenItsInAnotherLanguage() {
        let section = section(FakeLanguages(chosen: .georgian, shown: .georgian, device: .spanish))
        section.pick(nil)
        #expect(section.picked == nil)
        // The device's, which is the one it will open in.
        #expect(section.change == LanguageChange(picked: nil, language: .spanish, needsReopen: true))
    }
}
