import SwiftUI

struct WeekdayPicker: View {
    @Binding var selection: Set<Weekday>

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Weekday.inCalendarOrder()) { day in
                let isSelected = selection.contains(day)
                Button {
                    if isSelected {
                        selection.remove(day)
                    } else {
                        selection.insert(day)
                    }
                } label: {
                    Text(day.initial)
                        .font(.subheadline.weight(.semibold))
                        // The circle can't grow, so the letter can't outgrow it.
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(isSelected ? Color.accentColor : Color(.tertiarySystemFill), in: .circle)
                        .contentShape(.rect)
                }
                // Plain, or tapping anywhere in the row would press every day.
                .buttonStyle(.plain)
                .accessibilityLabel(day.name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .animation(.default, value: selection)
    }
}
