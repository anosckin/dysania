import SwiftUI
import UIKit

/// How to give alarms a volume of their own. Only Settings can do it.
struct VolumeHelpView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Alarm volume is an \(isPad ? "iPad" : "iPhone") setting. You can't change it in Dysania.")
                    step(Text("Go to \(Text("Settings").bold()) > \(Text(soundsPage).bold())"))
                    soundsRow
                    step(Text("Turn off \(Text("Match Ringtone Volume").bold()) under Alarms and Timers"))
                    step(Text("Drag the slider up until it's loud enough"))
                    alarmVolume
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
        }
        .accessibilityElement(children: .combine)
    }

    private var soundsRow: some View {
        SettingsPicture(title: "Settings") {
            SettingsPictureGroup {
                SettingsPictureFiller(width: 90)
                Divider()
                HStack(spacing: 12) {
                    Image(systemName: "speaker.wave.3.fill")
                        .font(.caption2)
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(.pink, in: .rect(cornerRadius: 6))
                    Text(soundsPage)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 9)
                Divider()
                SettingsPictureFiller(width: 60)
                SettingsPictureFiller(width: 110)
            }
        }
        .padding(.leading, 20)
    }

    private var alarmVolume: some View {
        SettingsPicture(title: soundsPage) {
            SettingsPictureGroup {
                SettingsPictureFiller(width: 120)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Alarms and Timers")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 14)
                SettingsPictureGroup {
                    Toggle("Match Ringtone Volume", isOn: .constant(false))
                        .padding(.vertical, 8)
                    Divider()
                    HStack(spacing: 10) {
                        Image(systemName: "speaker.fill")
                        Slider(value: .constant(0.85))
                            .tint(.blue)
                        Image(systemName: "speaker.wave.3.fill")
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 5)
                }
            }
            SettingsPictureGroup {
                SettingsPictureFiller(width: 80)
                SettingsPictureFiller(width: 80)
            }
        }
        .padding(.leading, 20)
    }

    private var isPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad
    }

    /// Settings names it differently on iPad.
    private var soundsPage: String {
        isPad ? "Sounds" : "Sounds & Haptics"
    }
}
