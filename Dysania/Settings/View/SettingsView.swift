import SwiftUI

struct SettingsView: View {
    @State private var viewModel = SettingsViewModel()

    var body: some View {
        @Bindable var viewModel = viewModel

        Group {
            switch viewModel.viewState {
            case .idle, .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loaded:
                // The puzzles unlock by themselves once the rings are over.
                TimelineView(.everyMinute) { context in
                    list(arePuzzlesLocked: viewModel.arePuzzlesLocked(at: context.date))
                }
            case let .error(error):
                ErrorStateView(error: error)
            }
        }
        .navigationTitle("Settings")
        .toolbarTitleDisplayMode(.inline)
        .sheet(isPresented: $viewModel.isPresentingConfigEditor) {
            ConfigEditorView(configId: viewModel.editingConfigId)
        }
        .fullScreenCover(item: $viewModel.trying) { kind in
            PuzzleTrialView(kind: kind, isMine: viewModel.isMine(kind))
        }
        .errorAlert($viewModel.alertError)
        .task { await viewModel.setup() }
    }

    private func list(arePuzzlesLocked: Bool) -> some View {
        List {
            ConfigSection(viewModel: viewModel)
            PuzzleSections(viewModel: viewModel, isLocked: arePuzzlesLocked)
        }
        .listStyle(.plain)
        .frame(maxWidth: 700)
        .animation(.default, value: viewModel.configs)
        .animation(.default, value: viewModel.puzzles)
        .animation(.default, value: arePuzzlesLocked)
    }
}

/// What to know comes first. Below the rows it would be off the screen.
struct SettingsHeader: View {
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
