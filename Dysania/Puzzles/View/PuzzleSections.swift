import SwiftUI

/// The puzzles in Settings: the ones that can come up, and the rest.
struct PuzzleSections: View {
    let viewModel: SettingsViewModel
    let isLocked: Bool

    var body: some View {
        Section {
            amount
            ForEach(viewModel.puzzles.kinds) { kind in
                PuzzleRow(kind: kind, isMine: true, isLocked: isLocked || !viewModel.canRemovePuzzle) {
                    Task { await viewModel.remove(kind) }
                } onTry: {
                    viewModel.trying = kind
                }
            }
        } header: {
            SettingsHeader(title: "Puzzles", text: text)
        }

        if !viewModel.otherPuzzles.isEmpty {
            Section {
                ForEach(viewModel.otherPuzzles) { kind in
                    PuzzleRow(kind: kind, isMine: false, isLocked: isLocked) {
                        viewModel.trying = kind
                    } onTry: {
                        viewModel.trying = kind
                    }
                }
            } header: {
                SettingsHeader(title: "More puzzles", text: "Solve one to add it.")
            }
        }
    }

    private var text: String {
        if isLocked { return "You can't change these until you're up." }
        return viewModel.canRemovePuzzle
            ? "A different one each morning. Tap one to try it."
            : "Keep at least one. Tap it to try it."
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

/// The button in front puts it in or takes it out, like in Control Center's settings.
/// The rest of the row tries it.
private struct PuzzleRow: View {
    let kind: PuzzleKind
    let isMine: Bool
    let isLocked: Bool
    let onChange: () -> Void
    let onTry: () -> Void

    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric private var iconWidth: CGFloat = 32

    var body: some View {
        HStack(spacing: 14) {
            Button(action: onChange) {
                Image(systemName: isMine ? "minus.circle" : "plus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(isMine ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                    .frame(minWidth: 32, minHeight: 44)
                    .contentShape(.rect)
            }
            .disabled(isLocked)
            .opacity(isLocked ? 0.3 : 1)
            .accessibilityLabel(isMine ? "Remove \(kind.name)" : "Add \(kind.name)")

            Button(action: onTry) {
                HStack(spacing: 12) {
                    Image(systemName: kind.icon)
                        .font(.title3)
                        .frame(width: iconWidth)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(kind.name)
                            Spacer(minLength: 0)
                            // Next to text that large there's no room for it.
                            if !textSize.isAccessibilitySize { difficulty }
                        }
                        Text(kind.about)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if textSize.isAccessibilitySize { difficulty }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .disabled(isLocked && !isMine)
            .accessibilityHint("Opens it to try")
        }
        .buttonStyle(.plain)
    }

    private var difficulty: some View {
        Text(kind.difficulty.name)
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
