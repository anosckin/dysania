import SwiftUI

/// The puzzles in Settings: the ones that can come up, and the rest.
struct PuzzleSections: View {
    let viewModel: PuzzleSectionsViewModel
    let isLocked: Bool

    var body: some View {
        Section {
            Group {
                amount
                ForEach(viewModel.settings.kinds) { kind in
                    PuzzleRow(kind: kind, isMine: true, isLocked: isLocked || !viewModel.canRemovePuzzle, amount: ownAmount(kind)) {
                        Task { await viewModel.remove(kind) }
                    } onTry: {
                        Task { await viewModel.open(kind) }
                    }
                }
            }
            .turnedOff(!isOn)
        } header: {
            // Never disabled. Turning them off while an alarm is going says why it can't be done.
            Toggle(isOn: Binding(get: { isOn }, set: { isOn in
                Task { await viewModel.setPuzzlesOn(isOn) }
            })) {
                SettingsHeader(
                    title: String(localized: "Puzzles"),
                    text: isLocked ? String(localized: "You can't change these until you're up.") : nil
                )
            }
            .tint(.accentColor)
            // The switch draws a little past its own edge, and the row cuts it off.
            .padding(.trailing, 4)
        }

        if !viewModel.otherPuzzles.isEmpty {
            Section {
                ForEach(viewModel.otherPuzzles) { kind in
                    PuzzleRow(kind: kind, isMine: false, isLocked: isLocked) {
                        Task { await viewModel.open(kind) }
                    } onTry: {
                        Task { await viewModel.open(kind) }
                    }
                }
                .turnedOff(!isOn)
            } header: {
                SettingsHeader(title: String(localized: "More puzzles"), text: String(localized: "Solve one to add it."))
                    .turnedOff(!isOn)
            }
        }
    }

    private var isOn: Bool {
        viewModel.settings.isOn
    }

    private func ownAmount(_ kind: PuzzleKind) -> AmountMenu {
        AmountMenu(kind: kind, settings: viewModel.settings, isLocked: isLocked) { amount in
            Task { await viewModel.setOwnAmount(kind, amount) }
        }
    }

    private var amount: some View {
        Stepper(
            value: Binding(get: { viewModel.settings.amount }, set: { amount in
                Task { await viewModel.setAmount(amount) }
            }),
            in: PuzzleSettings.amounts
        ) {
            LabeledContent("How many to solve") {
                Text("\(viewModel.settings.amount)")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(Color.primary)
                    .contentTransition(.numericText())
            }
        }
        .disabled(isLocked)
    }
}

private extension View {
    /// Still there to see what turning the puzzles on brings.
    func turnedOff(_ isOff: Bool) -> some View {
        disabled(isOff).opacity(isOff ? 0.4 : 1)
    }
}

/// How many to solve of one kind. Grey while it follows the others.
private struct AmountMenu: View {
    let kind: PuzzleKind
    let settings: PuzzleSettings
    let isLocked: Bool
    let onChange: (Int?) -> Void

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Menu {
            Picker("How many to solve", selection: Binding(get: { settings.ownAmounts[kind] }, set: { onChange($0) })) {
                Text("Same as the others (\(settings.amount))").tag(Int?.none)
                ForEach(PuzzleSettings.amounts, id: \.self) { amount in
                    Text("\(amount)").tag(Int?.some(amount))
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 4) {
                // On a line of its own, a number alone doesn't say what it is.
                Text(textSize.isAccessibilitySize ? String(localized: "\(settings.amount(for: kind)) to solve") : "\(settings.amount(for: kind))")
                    .font(.headline.monospacedDigit())
                    .contentTransition(.numericText())
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote)
            }
            .foregroundStyle(settings.ownAmounts[kind] == nil ? .secondary : .primary)
            .frame(minWidth: 44, minHeight: 44, alignment: textSize.isAccessibilitySize ? .leading : .trailing)
            .contentShape(.rect)
        }
        .menuOrder(.fixed)
        .disabled(isLocked)
        .opacity(isLocked ? 0.3 : 1)
        .accessibilityLabel("How many \(kind.name) to solve")
        .accessibilityValue("\(settings.amount(for: kind))")
    }
}

/// The button in front puts it in or takes it out, like in Control Center's settings.
/// The rest of the row tries it.
private struct PuzzleRow: View {
    let kind: PuzzleKind
    let isMine: Bool
    let isLocked: Bool
    var amount: AmountMenu?
    let onChange: () -> Void
    let onTry: () -> Void

    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric private var iconWidth: CGFloat = 32

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onChange) {
                Image(systemName: isMine ? "minus.circle" : "plus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(isMine ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                    .frame(minWidth: 32, minHeight: 44)
                    .contentShape(.rect)
            }
            .disabled(isLocked)
            .opacity(isLocked ? 0.3 : 1)
            .accessibilityLabel(isMine ? String(localized: "Remove \(kind.name)") : String(localized: "Add \(kind.name)"))

            HStack(spacing: 0) {
                // Not part of the button next to it. It would be centered on the text alone,
                // and out of line with the button in front once the amount goes below.
                Button(action: onTry) {
                    Image(systemName: kind.icon)
                        .font(.title3)
                        .frame(width: iconWidth)
                        .frame(minHeight: 44)
                        .padding(.trailing, 10)
                        .contentShape(.rect)
                }
                .disabled(isLocked && !isMine)
                .accessibilityHidden(true)

                // The difficulty and the amount go below text that large. Next to it there's
                // no room for them.
                layout {
                    Button(action: onTry) {
                        Text(kind.name)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .disabled(isLocked && !isMine)
                    .accessibilityValue(kind.worksWithVoiceOver ? String(localized: "Supports VoiceOver") : String(localized: "Doesn't support VoiceOver"))
                    .accessibilityHint("Opens it to try")

                    difficulty
                    amount
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var layout: AnyLayout {
        textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
    }

    private var difficulty: some View {
        HStack(spacing: 0) {
            VoiceOverMark(isSupported: kind.worksWithVoiceOver)
            // Tries it like the name does, so the row has no dead spot.
            Button(action: onTry) {
                Text(kind.difficulty.name)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .disabled(isLocked && !isMine)
            .accessibilityHidden(true)
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .fixedSize()
        .padding(.leading, textSize.isAccessibilitySize ? 0 : 8)
    }
}

/// Crossed out when the puzzle has to be seen. Tapping it says what it means. With
/// VoiceOver on, the row says it itself.
private struct VoiceOverMark: View {
    let isSupported: Bool

    @State private var isExplaining = false

    var body: some View {
        Button {
            isExplaining = true
        } label: {
            Image(systemName: "voiceover")
                .overlay {
                    // The symbol has no crossed-out version of its own.
                    if !isSupported {
                        GeometryReader { geometry in
                            Path { path in
                                path.move(to: .zero)
                                path.addLine(to: CGPoint(x: geometry.size.width, y: geometry.size.height))
                            }
                            .stroke(style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                        }
                    }
                }
                .frame(minWidth: 28, minHeight: 44)
                .contentShape(.rect)
        }
        .accessibilityHidden(true)
        .popover(isPresented: $isExplaining) {
            Text(isSupported ? "Supports VoiceOver" : "Doesn't support VoiceOver")
                .font(.subheadline)
                .padding()
                .presentationCompactAdaptation(.popover)
        }
    }
}

private extension PuzzleKind {
    var icon: String {
        switch self {
        case .missingNumber: "plus.forwardslash.minus"
        case .movingDots: "aqi.medium"
        case .rememberNumbers: "textformat.123"
        case .numbersAndLetters: "point.topleft.down.to.point.bottomright.curvepath"
        case .oneLine: "scribble"
        case .whichSide: "circle.lefthalf.filled"
        case .rememberSquares: "square.grid.2x2"
        }
    }
}
