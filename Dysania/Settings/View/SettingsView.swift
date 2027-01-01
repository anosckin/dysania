import SwiftUI

struct SettingsView: View {
    @State private var viewModel = SettingsViewModel()

    var body: some View {
        Group {
            switch viewModel.viewState {
            case .idle, .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case let .loaded(sections):
                SettingsList(sections: sections, isShowingDebug: viewModel.isShowingDebug)
            case let .error(error):
                ErrorStateView(error: error)
            }
        }
        .navigationTitle("Settings")
        .toolbarTitleDisplayMode(.inline)
        .task { await viewModel.setup() }
    }
}

/// Settings once it's all there. Each section gets its own view model.
private struct SettingsList: View {
    @State private var isPresentingDebug = false

    let sections: SettingsViewModel.Sections
    let isShowingDebug: Bool

    var body: some View {
        @Bindable var configs = sections.configs
        @Bindable var puzzles = sections.puzzles
        @Bindable var language = sections.language

        // The puzzles unlock by themselves once the rings are over.
        TimelineView(.everyMinute) { context in
            list(arePuzzlesLocked: puzzles.isLocked(at: context.date))
        }
        .sheet(item: $configs.sheet) { sheet in
            switch sheet {
            case .newConfig: ConfigEditorView(configId: nil)
            case let .config(id): ConfigEditorView(configId: id)
            case let .builtIn(severity): ConfigEditorView(configId: nil, builtIn: severity)
            }
        }
        .sheet(isPresented: $isPresentingDebug) {
            DebugView()
        }
        .fullScreenCover(item: $puzzles.trying) { kind in
            PuzzleTrialView(kind: kind, isMine: puzzles.isMine(kind))
        }
        .alert(
            "\(puzzles.confirming?.name ?? String(localized: "This Puzzle")) Doesn't Support VoiceOver",
            isPresented: Binding(get: { puzzles.confirming != nil }, set: { if !$0 { puzzles.confirming = nil } }),
            presenting: puzzles.confirming
        ) { kind in
            Button("Open Anyway") { puzzles.trying = kind }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("It won't come up while VoiceOver is on.")
        }
        .alert(
            language.change?.title(deviceName: LanguageSection.deviceName) ?? "",
            isPresented: Binding(get: { language.change != nil }, set: { if !$0 { language.change = nil } }),
            presenting: language.change
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { change in
            if let message = change.message { Text(message) }
        }
        .errorAlert($configs.alertError)
        .errorAlert($puzzles.alertError)
    }

    private func list(arePuzzlesLocked: Bool) -> some View {
        List {
            ConfigSection(viewModel: sections.configs)
            PuzzleSections(viewModel: sections.puzzles, isLocked: arePuzzlesLocked)
            LanguageSection(viewModel: sections.language)
            PrivacySection()
            if isShowingDebug {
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
        .animation(.default, value: sections.configs.configs)
        .animation(.default, value: sections.configs.standards)
        .animation(.default, value: sections.configs.newAlarmPlan)
        .animation(.default, value: sections.puzzles.settings)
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
