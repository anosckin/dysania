@testable import Dysania
import Foundation
import Testing

struct AppLanguageTests {
    @Test func aRegionDoesntMatter() {
        #expect(AppLanguage(code: "es") == .spanish)
        #expect(AppLanguage(code: "es-MX") == .spanish)
        #expect(AppLanguage(code: "ka-GE") == .georgian)
        #expect(AppLanguage(code: "en-GB") == .english)
    }

    @Test func aLanguageDysaniaIsntInIsNone() {
        #expect(AppLanguage(code: "fr-FR") == nil)
    }
}
