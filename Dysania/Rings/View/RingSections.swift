import SwiftUI

/// Sets rings by hand. Goes inside a form, as sections of its own. An alarm's
/// Custom and a config both use it, so anything added here shows up in both.
struct RingSections: View {
    @Binding var setup: RingSetup
    /// `nil` in a config, which has no time of its own. Clock times are then
    /// shown for an example.
    let upBy: ClockTime?

    @State private var exampleUpBy = ClockTime(hour: 7, minute: 0)

    var body: some View {
        // Not a segmented picker, because its text doesn't grow with the text size.
        Section("Set rings by") {
            PresetGrid(values: RingMode.allCases, columns: [2, 1]) { mode in
                PresetButton(text: mode.name, label: mode.name, isSelected: mode == setup.mode) {
                    withAnimation { setup.mode = mode }
                }
            }
            .padding(.vertical, 4)
        }

        if setup.mode == .times, upBy == nil {
            Section {
                LabeledContent("If you're up by") {
                    DatePicker("If you're up by", selection: $exampleUpBy.date, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                }
                .labeledContentStyle(ValueRowStyle())
            } footer: {
                Text("Only an example, to show real times below. The config works for any time.")
            }
        }

        Section {
            RingListEditor(setup: $setup, upBy: upBy ?? exampleUpBy)
        } header: {
            Text(setup.mode == .minutes ? String(localized: "Rings") : String(localized: "Rings at"))
        } footer: {
            if setup.rings.isEmpty {
                Text("Add at least one ring.")
                    .foregroundStyle(.red)
            }
        }
    }
}
