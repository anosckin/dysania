import SwiftUI
import UIKit

/// How to give alarms a volume of their own. Only Settings can do it.
struct VolumeHelpView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    step(settingsLink)
                    step(Text("Go to \(soundsPage)"))
                    step(Text("Turn off \(Text("Match Ringtone Volume").bold()) under Alarms and Timers"))
                    step(Text("Drag the slider up until it's loud enough"))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle("Alarm Volume")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                .flat()
            }
        }
        .presentationBackground(.background)
    }

    private func step(_ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("•")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            text
                // The link, which would be red.
                .tint(.primary)
        }
        .accessibilityElement(children: .combine)
    }

    /// As close as an app can link. There's nothing public that opens the page
    /// with the sounds.
    private var settingsLink: Text {
        var link = AttributedString("Open Settings")
        link.link = URL(string: UIApplication.openSettingsURLString)
        link.underlineStyle = .single
        return Text(link).bold()
    }

    /// Settings names it differently on iPad.
    private var soundsPage: Text {
        Text(UIDevice.current.userInterfaceIdiom == .pad ? "Sounds" : "Sounds & Haptics").bold()
    }
}
