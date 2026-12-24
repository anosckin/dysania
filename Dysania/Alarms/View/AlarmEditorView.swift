import SwiftUI

struct AlarmEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: AlarmEditorViewModel
    @State private var isNamingConfig = false

    init(alarmId: UUID?) {
        _viewModel = State(wrappedValue: AlarmEditorViewModel(alarmId: alarmId))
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
        .errorAlert($viewModel.permissionError) {
            OpenSettingsButton()
            Button("Not Now", role: .cancel) {}
        }
        .alert("Save as Config", isPresented: $isNamingConfig) {
            TextField("Name", text: $viewModel.configName)
                .textInputAutocapitalization(.words)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                Task { await viewModel.saveAsConfig() }
            }
        } message: {
            Text("Give these rings a name to use them on other alarms.")
        }
        .task { await viewModel.setup() }
    }

    private var form: some View {
        @Bindable var viewModel = viewModel
        // Four in a row or two by two, so Custom isn't left on a row of its own.
        let columns = viewModel.plans.count == 4 ? [4, 2, 1] : [3, 2, 1]

        return Form {
            Section("Be up by") {
                DatePicker("Be up by", selection: $viewModel.upBy.date, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
            }

            Section("How hard is it to get up?") {
                PresetGrid(values: viewModel.plans, columns: columns) { plan in
                    let name = viewModel.name(of: plan)
                    PresetButton(text: name, label: name, isSelected: plan == viewModel.plan) {
                        withAnimation { viewModel.pick(plan) }
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                if viewModel.plan == .custom {
                    RingListEditor(upBy: viewModel.upBy, rings: $viewModel.draftRings)
                } else {
                    RingTimesGrid(upBy: viewModel.upBy, rings: viewModel.draftRings.rings)
                }
            } header: {
                Text("Rings at")
            } footer: {
                RingListFooter(upBy: viewModel.upBy, rings: viewModel.draftRings)
            }

            if viewModel.plan == .custom {
                Section {
                    Button("Save as Config") { isNamingConfig = true }
                        .foregroundStyle(Color.primary)
                        .disabled(!viewModel.draftRings.isValid)
                } footer: {
                    Text("Keeps these rings, so you can use them on other alarms.")
                }
            }

            Section {
                WeekdayPicker(selection: $viewModel.weekdays)
            } header: {
                Text("Repeat")
            } footer: {
                if viewModel.weekdays.isEmpty {
                    Text("With no days picked, it only rings once.")
                }
            }
        }
    }
}
