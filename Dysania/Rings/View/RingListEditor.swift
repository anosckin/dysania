import SwiftUI

/// Sets rings by hand. Goes inside a form's section. Pressing a ring or Add Ring
/// opens a wheel, and nothing changes until the button under it is pressed.
struct RingListEditor: View {
    let upBy: ClockTime
    @Binding var rings: [DraftRing]

    /// The ring on the wheel. A copy, so closing the wheel leaves the list as it was.
    @State private var openRing: DraftRing?

    private var isAdding: Bool {
        guard let openRing else { return false }
        return !rings.contains { $0.id == openRing.id }
    }

    var body: some View {
        // On top, because a new ring starts out earlier than the others.
        Button {
            withAnimation { openRing = isAdding ? nil : rings.next }
        } label: {
            Label(isAdding ? "Cancel" : "Add Ring", systemImage: isAdding ? "xmark" : "plus")
                .foregroundStyle(Color.primary)
        }
        if isAdding, let openRing {
            wheel(for: openRing)
        }
        ForEach(rings) { ring in
            row(ring)
            if let openRing, openRing.id == ring.id {
                wheel(for: openRing)
            }
        }
    }

    private func row(_ ring: DraftRing) -> some View {
        let isOpen = openRing?.id == ring.id
        let time = upBy.earlier(by: ring.minutesBefore).text

        return HStack {
            Button {
                withAnimation { openRing = isOpen ? nil : ring }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(time)
                        .monospacedDigit()
                    Text(ring.leadText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(isOpen ? "Closes the time" : "Changes the time")

            Button {
                withAnimation {
                    rings.removeAll { $0.id == ring.id }
                    if isOpen { openRing = nil }
                }
            } label: {
                Image(systemName: "trash")
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(time)")
        }
    }

    private func wheel(for ring: DraftRing) -> some View {
        let time = upBy.earlier(by: ring.minutesBefore)

        return VStack(spacing: 12) {
            DatePicker("Ring time", selection: Binding {
                time.date
            } set: { date in
                var picked = upBy
                picked.date = date
                openRing?.minutesBefore = picked.minutes(before: upBy)
            }, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .frame(maxWidth: .infinity)
            Text(ring.leadText)
                .font(.subheadline)
                .foregroundStyle(ring.isTooLate ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            Button(isAdding ? "Add \(time.text)" : "Change to \(time.text)") {
                withAnimation {
                    rings.put(ring)
                    openRing = nil
                }
            }
            .buttonStyle(SolidButtonStyle())
            .disabled(ring.isTooLate)
        }
        .padding(.bottom, 8)
        // The line below would start at the button's text otherwise.
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }
}

/// What has to change before the rings can be saved.
struct RingListFooter: View {
    let rings: [DraftRing]

    var body: some View {
        if rings.isEmpty {
            Text("Add at least one ring.")
                .foregroundStyle(.red)
        }
    }
}
