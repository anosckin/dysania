import SwiftUI

struct ConfigEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: ConfigEditorViewModel

    /// `builtIn` is for changing one of the built-in ones, which have no id.
    init(configId: UUID?, builtIn: Severity? = nil) {
        _viewModel = State(wrappedValue: ConfigEditorViewModel(configId: configId, builtIn: builtIn))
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

            RingSections(setup: $viewModel.ringSetup, upBy: nil)

            Section {
                Toggle("Use for New Alarms", isOn: $viewModel.isForNewAlarms)
                    .tint(.accentColor)
            }

            if let usedBy = viewModel.usedByText {
                Section {
                    Text(usedBy)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
            }
        }
    }
}
