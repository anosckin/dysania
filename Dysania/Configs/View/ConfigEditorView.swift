import SwiftUI

struct ConfigEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: ConfigEditorViewModel

    init(configId: UUID?) {
        _viewModel = State(wrappedValue: ConfigEditorViewModel(configId: configId))
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        NavigationStack {
            Group {
                switch viewModel.viewState {
                case .idle, .loading:
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .loaded:
                    form
                case let .error(error):
                    ErrorStateView(error: error)
                }
            }
            .navigationTitle(viewModel.title)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                .flat()
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            if await viewModel.save() { dismiss() }
                        }
                    }
                    .disabled(!viewModel.canSave)
                }
                .flat()
            }
        }
        .errorAlert($viewModel.alertError)
        .task { await viewModel.setup() }
    }

    private var form: some View {
        @Bindable var viewModel = viewModel

        return Form {
            Section {
                TextField("Name", text: $viewModel.name)
                    .textInputAutocapitalization(.words)
            }

            // Not a segmented picker, because its text doesn't grow with the text size.
            Section("Set rings by") {
                PresetGrid(values: RingMode.allCases, columns: [2, 1]) { mode in
                    PresetButton(text: mode.name, label: mode.name, isSelected: mode == viewModel.ringMode) {
                        withAnimation { viewModel.ringMode = mode }
                    }
                }
                .padding(.vertical, 4)
            }

            if viewModel.ringMode == .times {
                Section {
                    LabeledContent("If you're up by") {
                        DatePicker("If you're up by", selection: $viewModel.exampleUpBy.date, displayedComponents: .hourAndMinute)
                            .labelsHidden()
                    }
                    .labeledContentStyle(ValueRowStyle())
                } footer: {
                    Text("Only an example, to show real times below. The config works for any time.")
                }
            }

            Section {
                RingListEditor(mode: viewModel.ringMode, upBy: viewModel.exampleUpBy, rings: $viewModel.draftRings)
            } header: {
                Text(viewModel.ringMode == .minutes ? "Rings" : "Rings at")
            } footer: {
                RingListFooter(rings: viewModel.draftRings)
            }
        }
    }
}
