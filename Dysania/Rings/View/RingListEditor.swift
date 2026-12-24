import SwiftUI

/// Sets rings by hand. Goes inside a form's section. Pressing a ring or Add Ring
/// opens a wheel, and nothing changes until the button under it is pressed.
struct RingListEditor: View {
    let mode: RingMode
    let upBy: ClockTime
    @Binding var rings: [DraftRing]

    /// The ring on the wheel. A copy, so closing the wheel leaves the list as it was.
    @State private var openRing: DraftRing?
    /// A wheel's text doesn't grow with the text size by itself.
    @ScaledMetric(relativeTo: .title2) private var wheelTextSize: CGFloat = 22

    private var isAdding: Bool {
        guard let openRing else { return false }
        return !rings.contains { $0.id == openRing.id }
    }

    var body: some View {
        // On top, because a new ring starts out earlier than the others.
        Button {
            withAnimation { openRing = isAdding ? nil : rings.next(atMost: mode.limit) }
        } label: {
            Label(isAdding ? "Cancel" : "Add Ring", systemImage: isAdding ? "xmark" : "plus")
                .foregroundStyle(Color.primary)
        }
        .onChange(of: mode) { openRing = nil }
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
        let title = mode == .minutes ? ring.leadText : upBy.earlier(by: ring.minutesBefore).text

        return HStack {
            Button {
                // Set as a time, it can be further back than the minutes go.
                var copy = ring
                copy.minutesBefore = min(ring.minutesBefore, mode.limit)
                withAnimation { openRing = isOpen ? nil : copy }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .monospacedDigit()
                    if mode == .times {
                        Text(ring.leadText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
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
            .accessibilityLabel("Remove \(title)")
        }
    }

    private func wheel(for ring: DraftRing) -> some View {
        let time = upBy.earlier(by: ring.minutesBefore)
        let title = mode == .minutes ? "\(ring.minutesBefore) min before" : time.text

        return VStack(spacing: 12) {
            switch mode {
            case .minutes:
                Picker("Minutes before", selection: Binding {
                    ring.minutesBefore
                } set: { minutes in
                    openRing?.minutesBefore = minutes
                }) {
                    ForEach(0 ... mode.limit, id: \.self) { minutes in
                        Text("\(minutes) min")
                            // The rows don't get taller, and any bigger they'd overlap.
                            .font(.system(size: min(wheelTextSize, 28)).monospacedDigit())
                    }
                }
                .pickerStyle(.wheel)
                .labelsHidden()
            case .times:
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
            }
            Button(isAdding ? "Add \(title)" : "Change to \(title)") {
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
