import SwiftUI
import UIKit

/// The language in Settings.
struct LanguageSection: View {
    let viewModel: SettingsViewModel

    var body: some View {
        Section {
            Picker("Language", selection: Binding(get: { viewModel.language }, set: { viewModel.setLanguage($0) })) {
                Text("Same as \(deviceName)").tag(AppLanguage?.none)
                ForEach(AppLanguage.allCases) { language in
                    Text(verbatim: language.name).tag(AppLanguage?.some(language))
                }
            }
            .tint(.secondary)
        } header: {
            SettingsHeader(
                title: String(localized: "Language"),
                text: viewModel.needsReopen
                    ? String(localized: "Close Dysania and open it again to see it.")
                    : String(localized: "Changes the next time you open Dysania.")
            )
        }
    }

    private var deviceName: String {
        UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
    }
}
