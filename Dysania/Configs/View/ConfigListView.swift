import SwiftUI

struct ConfigListView: View {
    @State private var viewModel = ConfigListViewModel()

    var body: some View {
        @Bindable var viewModel = viewModel

        Group {
            switch viewModel.viewState {
            case .idle, .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loaded:
                if viewModel.configs.isEmpty {
                    ContentUnavailableView(
                        "No Configs Yet",
                        systemImage: "slider.horizontal.3",
                        description: Text("Use the + button to save rings you can use on any alarm.")
                    )
                } else {
                    configList
                }
            case let .error(error):
                ErrorStateView(error: error)
            }
        }
        .animation(.default, value: viewModel.configs)
        .navigationTitle("Configs")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    viewModel.presentNewConfig()
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add Config")
            }
            .flat()
        }
        .sheet(isPresented: $viewModel.isPresentingEditor) {
            ConfigEditorView(configId: viewModel.editingConfigId)
        }
        .errorAlert($viewModel.alertError)
        .task { await viewModel.setup() }
    }

    private var configList: some View {
        List(viewModel.configs) { config in
            Button {
                viewModel.presentEdit(id: config.id)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(config.name)
                    Text(config.ringsText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .swipeActions(edge: .trailing) {
                // Not destructive here: that hides the row before it's deleted, and
                // deleting can be refused.
                deleteButton(config)
                    .tint(.red)
            }
            .contextMenu {
                deleteButton(config, role: .destructive)
            }
        }
        .listStyle(.plain)
        .frame(maxWidth: 700)
    }

    private func deleteButton(_ config: RingConfig, role: ButtonRole? = nil) -> some View {
        Button(role: role) {
            Task { await viewModel.delete(config) }
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }
}

private extension RingConfig {
    var ringsText: String {
        let first = DraftRing(minutesBefore: rings.first ?? 0).leadText
        return rings.count == 1 ? "1 ring · \(first)" : "\(rings.count) rings · First \(first)"
    }
}
