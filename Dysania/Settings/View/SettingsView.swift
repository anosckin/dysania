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
        .alert(
            "\(viewModel.confirming?.name ?? String(localized: "This Puzzle")) Doesn't Support VoiceOver",
            isPresented: Binding(get: { viewModel.confirming != nil }, set: { if !$0 { viewModel.confirming = nil } }),
            presenting: viewModel.confirming
        ) { kind in
            Button("Open Anyway") { viewModel.trying = kind }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("It won't come up while VoiceOver is on.")
        }
        .alert(
            "Reopen Dysania to Change the Language",
            isPresented: Binding(get: { viewModel.reopenLanguage != nil }, set: { if !$0 { viewModel.reopenLanguage = nil } }),
            presenting: viewModel.reopenLanguage
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { language in
            Text("It switches to \(language.name) the next time you open it.")
        }
        .errorAlert($viewModel.alertError)
        .task { await viewModel.setup() }
    }

    private func list(arePuzzlesLocked: Bool) -> some View {
        List {
            ConfigSection(viewModel: viewModel)
            PuzzleSections(viewModel: viewModel, isLocked: arePuzzlesLocked)
            LanguageSection(viewModel: viewModel)
        }
        .listStyle(.plain)
        .frame(maxWidth: 700)
        .animation(.default, value: viewModel.configs)
        .animation(.default, value: viewModel.standards)
        .animation(.default, value: viewModel.puzzles)
        .animation(.default, value: arePuzzlesLocked)
    }
}

/// What to know comes first. Below the rows it would be off the screen.
struct SettingsHeader: View {
    let title: String
    var text: String?
    /// What a symbol in the rows means. The rows say it themselves with VoiceOver on.
    var legend: Text?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // A heading, not a line of the list.
            Text(title)
                .font(.title2.bold())
                .foregroundStyle(Color.primary)
            if let text {
                Text(text)
                    .font(.subheadline)
                    .fontWeight(.regular)
                    .contentTransition(.opacity)
            }
            if let legend {
                legend
                    .font(.subheadline)
                    .fontWeight(.regular)
                    .accessibilityHidden(true)
            }
        }
        // Or large text is cut off.
        .fixedSize(horizontal: false, vertical: true)
    }
}
