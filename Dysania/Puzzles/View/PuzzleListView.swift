import SwiftUI

struct PuzzleListView: View {
    @State private var viewModel = PuzzleListViewModel()

    var body: some View {
        @Bindable var viewModel = viewModel

        Group {
            switch viewModel.viewState {
            case .idle, .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loaded:
                // Unlocks by itself once the rings are over.
                TimelineView(.everyMinute) { context in
                    list(isLocked: viewModel.isLocked(at: context.date))
                }
            case let .error(error):
                ErrorStateView(error: error)
            }
        }
        .navigationTitle("Puzzles")
        .toolbarTitleDisplayMode(.inline)
        .fullScreenCover(item: $viewModel.trying) { kind in
            PuzzleTrialView(kind: kind, isMine: viewModel.isMine(kind))
        }
        .errorAlert($viewModel.alertError)
        .task { await viewModel.setup() }
    }

    private func list(isLocked: Bool) -> some View {
        List {
            Section {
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
            } footer: {
                if isLocked {
                    Text("You can't change your puzzles until you're up.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        // Its line would make it look like one more row.
                        .listSectionSeparator(.hidden, edges: .bottom)
                }
            }

            Section {
                ForEach(viewModel.settings.kinds) { kind in
                    PuzzleRow(kind: kind, isMine: true, isLocked: isLocked || !viewModel.canRemove) {
                        Task { await viewModel.remove(kind) }
                    } onTry: {
                        viewModel.trying = kind
                    }
                }
            } header: {
                PuzzleHeader(
                    title: "Your puzzles",
                    text: viewModel.canRemove || isLocked
                        ? "You get a different one each morning. Tap one to try it."
                        : "Keep at least one. Tap it to try it."
                )
            }

            if !viewModel.others.isEmpty {
                Section {
                    ForEach(viewModel.others) { kind in
                        PuzzleRow(kind: kind, isMine: false, isLocked: isLocked) {
                            viewModel.trying = kind
                        } onTry: {
                            viewModel.trying = kind
                        }
                    }
                } header: {
                    PuzzleHeader(title: "More puzzles", text: "Solve one to add it.")
                }
            }
        }
        .listStyle(.plain)
        .frame(maxWidth: 700)
        .animation(.default, value: viewModel.settings)
        .animation(.default, value: isLocked)
    }
}

/// What to know comes first. Below the puzzles it would be off the screen.
private struct PuzzleHeader: View {
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(text)
                .font(.subheadline)
                .fontWeight(.regular)
                .contentTransition(.opacity)
        }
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
                        Text(kind.name)
                        Text(kind.about)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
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
