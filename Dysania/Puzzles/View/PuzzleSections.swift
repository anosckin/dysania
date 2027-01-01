import SwiftUI

/// The puzzles in Settings: the ones that can come up, and the rest.
struct PuzzleSections: View {
    let viewModel: SettingsViewModel
    let isLocked: Bool

    var body: some View {
        Section {
            Group {
                amount
                ForEach(viewModel.puzzles.kinds) { kind in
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
                    text: isLocked ? String(localized: "You can't change these until you're up.") : nil,
                    legend: Text("\(Image(systemName: "voiceover")) Supports VoiceOver")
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
        viewModel.puzzles.isOn
    }

    private func ownAmount(_ kind: PuzzleKind) -> AmountMenu {
        AmountMenu(kind: kind, settings: viewModel.puzzles, isLocked: isLocked) { amount in
            Task { await viewModel.setOwnAmount(kind, amount) }
        }
    }

    private var amount: some View {
        Stepper(
            value: Binding(get: { viewModel.puzzles.amount }, set: { amount in
                Task { await viewModel.setAmount(amount) }
            }),
            in: PuzzleSettings.amounts
        ) {
            LabeledContent("How many to solve") {
                Text("\(viewModel.puzzles.amount)")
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

                layout {
                    Button(action: onTry) {
                        // In the middle of the row like the amount next to it, and not up on
                        // the name's line, where the two look out of step.
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(kind.name)
                                // Next to text that large there's no room for it.
                                if textSize.isAccessibilitySize { difficulty }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            if !textSize.isAccessibilitySize { difficulty }
                        }
                        .contentShape(.rect)
                    }
                    .disabled(isLocked && !isMine)
                    .accessibilityValue(kind.worksWithVoiceOver ? String(localized: "Supports VoiceOver") : String(localized: "Doesn't support VoiceOver"))
                    .accessibilityHint("Opens it to try")

                    amount
                }
            }
        }
        .buttonStyle(.plain)
    }

    /// The amount goes below text that large, for the same reason as the difficulty.
    private var layout: AnyLayout {
        textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
    }

    private var difficulty: some View {
        HStack(spacing: 4) {
            if kind.worksWithVoiceOver {
                Image(systemName: "voiceover")
                    .accessibilityHidden(true)
            }
            Text(kind.difficulty.name)
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .fixedSize()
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
