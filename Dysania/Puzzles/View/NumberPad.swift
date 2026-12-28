import SwiftUI

/// Large keys right under the puzzle. The iOS keyboard covers half of it, and on iPad
/// it's far away. A keyboard that's plugged in works too.
struct NumberPad: View {
    @Environment(\.puzzleSize) private var size
    @FocusState private var isFocused: Bool

    @Binding var digits: [Int]
    let limit: Int
    var isEnabled = true
    /// Also while it's off, because Return is for the button below: Check or Next.
    let onReturn: () -> Void

    var body: some View {
        Grid(horizontalSpacing: 8 * size.scale, verticalSpacing: 8 * size.scale) {
            ForEach(0 ..< 3) { row in
                GridRow {
                    ForEach(row * 3 + 1 ..< row * 3 + 4, id: \.self, content: key)
                }
            }
            GridRow {
                Color.clear.gridCellUnsizedAxes(.vertical)
                key(0)
                Button(action: delete) {
                    Image(systemName: "delete.backward")
                        .font(.system(size: 24 * size.scale))
                        .frame(maxWidth: .infinity)
                        .frame(height: keyHeight)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Delete")
            }
        }
        .frame(width: size.width)
        // Not `disabled`, or it would stop listening to the keyboard.
        .allowsHitTesting(isEnabled)
        .opacity(isEnabled ? 1 : 0.3)
        .animation(.default, value: isEnabled)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(characters: .decimalDigits) { press in
            guard let digit = press.characters.first?.wholeNumberValue else { return .ignored }
            type(digit)
            return .handled
        }
        .onKeyPress(.delete) {
            delete()
            return .handled
        }
        .onKeyPress(.return) {
            onReturn()
            return .handled
        }
        .onAppear { isFocused = true }
    }

    private var keyHeight: CGFloat {
        (size.isSideways ? 56 : 60) * size.scale
    }

    private func key(_ digit: Int) -> some View {
        Button {
            type(digit)
        } label: {
            Text(verbatim: "\(digit)")
        }
        .buttonStyle(KeyStyle(height: keyHeight))
    }

    private func type(_ digit: Int) {
        guard isEnabled, digits.count < limit else { return }
        digits.append(digit)
    }

    private func delete() {
        guard isEnabled else { return }
        _ = digits.popLast()
    }
}

private struct KeyStyle: ButtonStyle {
    let height: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)

        configuration.label
            .font(.system(size: height * 0.48))
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(.primary.opacity(configuration.isPressed ? 0.2 : 0), in: shape)
            .overlay { shape.strokeBorder(.tertiary) }
            .contentShape(shape)
    }
}

/// A place for something to type, with a line under it. Red is where the next one goes.
struct NumberSlot: View {
    enum Look {
        case empty
        case next
        case filled
        /// What should have been there.
        case answer
    }

    @Environment(\.puzzleSize) private var size

    let text: String
    let look: Look

    var body: some View {
        Text(verbatim: text.isEmpty ? " " : text)
            .fontWeight(look == .answer ? .semibold : .light)
            .contentTransition(.numericText())
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4 * size.scale)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(line)
                    .frame(height: 3)
            }
            .animation(.default, value: look)
            .animation(.default, value: text)
    }

    private var line: AnyShapeStyle {
        switch look {
        case .next: AnyShapeStyle(.tint)
        case .answer: AnyShapeStyle(.primary)
        case .empty, .filled: AnyShapeStyle(.tertiary)
        }
    }
}
