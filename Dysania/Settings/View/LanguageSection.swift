import SwiftUI
import UIKit

/// The language in Settings.
struct LanguageSection: View {
    let viewModel: SettingsViewModel

    var body: some View {
        Section {
            Picker("Language", selection: Binding(get: { viewModel.language }, set: { viewModel.setLanguage($0) })) {
                Text("Same as \(Self.deviceName)").tag(AppLanguage?.none)
                ForEach(AppLanguage.allCases) { language in
                    Text(verbatim: language.name).tag(AppLanguage?.some(language))
                }
            }
            .tint(.secondary)
        } header: {
            // No heading: the row says what it is. Only room above, to set it apart.
            Color.clear
                .frame(height: 16)
                .accessibilityHidden(true)
        }
    }

    static var deviceName: String {
        UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
    }
}
