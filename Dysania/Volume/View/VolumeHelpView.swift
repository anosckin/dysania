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
                    step(Text("Open the \(Text(settingsName).bold()) app and go to \(Text(soundsName).bold())"))
                    if !isPad { settingsList }
                    step(Text("Turn off \(Text("Match Ringtone Volume").bold()) under Alarms and Timers"))
                    step(Text("Drag the slider up until it's loud enough"))
                    if isPad { splitSettings } else { SettingsPicture { soundsPage } }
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

    // MARK: - Pictures

    private var settingsList: some View {
        SettingsPicture {
            SettingsPicturePage(title: settingsName) {
                SettingsPictureGroup {
                    SettingsPictureFiller(width: 90)
                    Divider()
                    HStack {
                        soundsRow
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    Divider()
                    SettingsPictureFiller(width: 60)
                    SettingsPictureFiller(width: 110)
                }
            }
        }
    }

    /// On iPad, Settings shows its list and the page next to each other.
    private var splitSettings: some View {
        SettingsPicture(width: 480) {
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 0) {
                    SettingsPictureFiller(width: 70)
                        .padding(.horizontal, 10)
                    soundsRow
                        .padding(.horizontal, 10)
                        .background(Color.settingsSelection, in: .capsule)
                    ForEach([50, 80, 60, 70], id: \.self) { width in
                        SettingsPictureFiller(width: width)
                            .padding(.horizontal, 10)
                    }
                }
                .padding([.horizontal, .top], 8)
                .frame(maxWidth: 150, maxHeight: .infinity, alignment: .top)
                .background(Color.settingsSidebar)
                soundsPage
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var soundsRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "speaker.wave.3.fill")
                .font(.caption2)
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(.pink, in: .rect(cornerRadius: 6))
            Text(soundsName)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 9)
    }

    private var soundsPage: some View {
        SettingsPicturePage(title: soundsName) {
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
    }

    /// Apple's app, under a key of its own. iOS isn't in every language Dysania is, and
    /// there it keeps its English name while Dysania's own Settings doesn't.
    private var settingsName: String {
        String(localized: "Settings app", defaultValue: "Settings")
    }

    /// iPads have no haptics, so Settings leaves them out of the name there.
    private var soundsName: String {
        isPad ? String(localized: "Sounds") : String(localized: "Sounds & Haptics")
    }

    private var isPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad
    }
}
