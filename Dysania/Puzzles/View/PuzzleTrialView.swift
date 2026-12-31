import SwiftUI

/// One puzzle in full, to try it or to add it.
struct PuzzleTrialView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: PuzzleTrialViewModel

    init(kind: PuzzleKind, isMine: Bool) {
        _viewModel = State(wrappedValue: PuzzleTrialViewModel(kind: kind, isMine: isMine))
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        NavigationStack {
            Group {
                if viewModel.step == .notAdded {
                    PuzzleEnd(
                        title: String(localized: "You Solved It"),
                        text: String(localized: "It isn't in your puzzles yet."),
                        button: String(localized: "Add \(viewModel.kind.name)")
                    ) {
                        Task { await viewModel.add() }
                    }
                } else if let round = viewModel.round {
                    PuzzleView(round: round)
                }
            }
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Back") { dismiss() }
                }
                .flat()
                ToolbarItem(placement: .principal) {
                    PuzzleTitle(title: viewModel.kind.name, subtitle: viewModel.isMine ? nil : String(localized: "Solve it to add it"))
                }
            }
        }
        .animation(.default, value: viewModel.step)
        .errorAlert($viewModel.alertError)
        .onChange(of: viewModel.step) { _, step in
            if step == .done { dismiss() }
        }
    }
}
