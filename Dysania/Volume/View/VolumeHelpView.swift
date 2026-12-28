import SwiftUI
import UIKit

/// How to give alarms a volume of their own. Only Settings can do it.
struct VolumeHelpView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("You only have to do this once on this device.")
                        .foregroundStyle(.secondary)
                    step(1, Text("\(settingsLink), then \(soundsPage)."))
                    step(2, Text("Under Alarms and Timers, turn off \(Text("Match Ringtone Volume").bold())."))
                    step(3, Text("Drag its slider up until it's loud enough."))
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

    private func step(_ number: Int, _ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(number, format: .number)
                .monospacedDigit()
                .foregroundStyle(.secondary)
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
