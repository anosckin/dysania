import SwiftUI

/// The list in `RingSections`. Pressing a ring or Add Ring opens a wheel, and
/// nothing changes until the button under it is pressed.
struct RingListEditor: View {
    @Binding var setup: RingSetup
    let upBy: ClockTime

    /// A wheel's text doesn't grow with the text size by itself.
    @ScaledMetric(relativeTo: .title2) private var wheelTextSize: CGFloat = 22

    var body: some View {
        // On top, because a new ring starts out earlier than the others.
        Button {
            withAnimation { setup.openRing = setup.isAdding ? nil : setup.rings.next(atMost: setup.mode.limit) }
        } label: {
            Label(setup.isAdding ? String(localized: "Cancel") : String(localized: "Add Ring"), systemImage: setup.isAdding ? "xmark" : "plus")
                .foregroundStyle(Color.primary)
        }
        if setup.isAdding, let openRing = setup.openRing {
            wheel(for: openRing)
        }
        ForEach(setup.rings) { ring in
            if ring.isUpBy {
                upByRow(ring)
            } else {
                row(ring)
            }
            if let openRing = setup.openRing, openRing.id == ring.id {
                wheel(for: openRing)
            }
        }
    }

    /// Nothing to press: it always rings.
    private func upByRow(_ ring: DraftRing) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if setup.mode == .times {
                Text(upBy.text)
                    .monospacedDigit()
            }
            Text(ring.leadText)
                .font(setup.mode == .times ? .subheadline : .body)
                .foregroundStyle(setup.mode == .times ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }

    private func row(_ ring: DraftRing) -> some View {
        let isOpen = setup.openRing?.id == ring.id
        let title = setup.mode == .minutes ? ring.leadText : upBy.earlier(by: ring.minutesBefore).text

        return HStack {
            Button {
                // Set as a time, it can be further back than the minutes go.
                var copy = ring
                copy.minutesBefore = min(ring.minutesBefore, setup.mode.limit)
                withAnimation { setup.openRing = isOpen ? nil : copy }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .monospacedDigit()
                    if setup.mode == .times {
                        Text(ring.leadText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(isOpen ? String(localized: "Closes the time") : String(localized: "Changes the time"))

            Button {
                withAnimation {
                    setup.rings.remove(ring)
                    if isOpen { setup.openRing = nil }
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
        let title = setup.mode == .minutes ? String(localized: "\(ring.minutesBefore) min before") : time.text

        return VStack(spacing: 12) {
            switch setup.mode {
            case .minutes:
                Picker("Minutes before", selection: Binding {
                    ring.minutesBefore
                } set: { minutes in
                    setup.openRing?.minutesBefore = minutes
                }) {
                    ForEach(0 ... setup.mode.limit, id: \.self) { minutes in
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
                    setup.openRing?.minutesBefore = picked.minutes(before: upBy)
                }, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                Text(ring.leadText)
                    .font(.subheadline)
                    .foregroundStyle(ring.isTooLate ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            }
            Button(setup.isAdding ? String(localized: "Add \(title)") : String(localized: "Change to \(title)")) {
                withAnimation {
                    setup.rings.put(ring)
                    setup.openRing = nil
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
