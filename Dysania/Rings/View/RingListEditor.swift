import SwiftUI

/// Sets rings by hand. Goes inside a form's section. Pressing a ring opens a
/// wheel for its time, and closing it puts the rings back in order. Not while
/// it's open, or the row would move away under the finger.
struct RingListEditor: View {
    let upBy: ClockTime
    @Binding var rings: [DraftRing]

    @State private var openRingId: UUID?

    var body: some View {
        // On top, because a new ring starts out earlier than the others.
        Button {
            let ring = rings.next
            withAnimation {
                rings.sort { $0.minutesBefore > $1.minutesBefore }
                rings.insert(ring, at: 0)
                openRingId = ring.id
            }
        } label: {
            Label("Add Ring", systemImage: "plus")
                .foregroundStyle(Color.primary)
        }
        ForEach($rings) { $ring in
            row(ring)
            if openRingId == ring.id {
                DatePicker("Ring time", selection: time(of: $ring), displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func row(_ ring: DraftRing) -> some View {
        let isOpen = openRingId == ring.id

        return HStack {
            Button {
                withAnimation {
                    openRingId = isOpen ? nil : ring.id
                    rings.sort { $0.minutesBefore > $1.minutesBefore }
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(upBy.earlier(by: ring.minutesBefore).text)
                        .monospacedDigit()
                        // Red only when it's wrong. The accent color is red too, so it
                        // can't mark the open one.
                        .foregroundStyle(ring.isTooLate ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                    Text(ring.leadText)
                        .font(.subheadline)
                        .foregroundStyle(ring.isTooLate ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(isOpen ? "Closes the time" : "Changes the time")

            Button {
                withAnimation { rings.removeAll { $0.id == ring.id } }
            } label: {
                Image(systemName: "trash")
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(upBy.earlier(by: ring.minutesBefore).text)")
        }
    }

    private func time(of ring: Binding<DraftRing>) -> Binding<Date> {
        Binding {
            upBy.earlier(by: ring.wrappedValue.minutesBefore).date
        } set: { date in
            var time = upBy
            time.date = date
            ring.wrappedValue.minutesBefore = time.minutes(before: upBy)
        }
    }
}

/// What has to change before the rings can be saved.
struct RingListFooter: View {
    let upBy: ClockTime
    let rings: [DraftRing]

    var body: some View {
        if rings.isEmpty {
            Text("Add at least one ring.")
                .foregroundStyle(.red)
        } else if !rings.isValid {
            Text("Every ring has to be at or before \(upBy.text).")
                .foregroundStyle(.red)
        }
    }
}
