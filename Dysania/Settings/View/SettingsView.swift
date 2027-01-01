import SwiftUI

struct SettingsView: View {
    @State private var viewModel = SettingsViewModel()
    @State private var isPresentingDebug = false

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
            ConfigEditorView(configId: viewModel.editingConfigId, builtIn: viewModel.editingStandard)
        }
        .sheet(isPresented: $isPresentingDebug) {
            DebugView()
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
            viewModel.languageChange?.title(deviceName: LanguageSection.deviceName) ?? "",
            isPresented: Binding(get: { viewModel.languageChange != nil }, set: { if !$0 { viewModel.languageChange = nil } }),
            presenting: viewModel.languageChange
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { change in
            if let message = change.message { Text(message) }
        }
        .errorAlert($viewModel.alertError)
        .task { await viewModel.setup() }
    }

    private func list(arePuzzlesLocked: Bool) -> some View {
        List {
            ConfigSection(viewModel: viewModel)
            PuzzleSections(viewModel: viewModel, isLocked: arePuzzlesLocked)
            LanguageSection(viewModel: viewModel)
            PrivacySection()
            if viewModel.isShowingDebug {
                Button {
                    isPresentingDebug = true
                } label: {
                    Text(verbatim: "Debug")
                }
                .tint(.secondary)
            }
        }
        .listStyle(.plain)
        .scrollIndicators(.hidden)
        .frame(maxWidth: 700)
        .animation(.default, value: viewModel.configs)
        .animation(.default, value: viewModel.standards)
        .animation(.default, value: viewModel.newAlarmPlan)
        .animation(.default, value: viewModel.puzzles)
        .animation(.default, value: arePuzzlesLocked)
    }
}

/// What to know comes first. Below the rows it would be off the screen.
struct SettingsHeader: View {
    let title: String
    var text: String?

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
        }
        // Or large text is cut off.
        .fixedSize(horizontal: false, vertical: true)
    }
}
