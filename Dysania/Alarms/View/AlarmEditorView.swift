import SwiftUI

struct AlarmEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: AlarmEditorViewModel
    @State private var isNamingConfig = false
    @State private var isPresentingSiriHelp = false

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
                        // The form's colour, so the sheet doesn't change colour when it loads.
                        .background(Color(.systemGroupedBackground))
                case .loaded:
                    form.safeAreaInset(edge: .bottom) {
                        if viewModel.isShowingSiriTip {
                            SiriTipBar(onOpen: { isPresentingSiriHelp = true }) {
                                Task { await viewModel.closeSiriTip() }
                            }
                            // It comes with the form, so only its leaving is animated.
                            .transition(.asymmetric(
                                insertion: .identity, removal: .move(edge: .bottom).combined(with: .opacity)
                            ))
                        }
                    }
                case let .error(error):
                    ErrorStateView(error: error)
                }
            }
            .animation(.default, value: viewModel.isShowingSiriTip)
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
        .sheet(isPresented: $isPresentingSiriHelp) {
            SiriHelpView()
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

            Section {
                TextField("Name", text: $viewModel.name)
                    .textInputAutocapitalization(.words)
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

            if viewModel.plan == .custom {
                RingSections(setup: $viewModel.ringSetup, upBy: viewModel.upBy)

                Section {
                    Button("Save as Config") { isNamingConfig = true }
                        .foregroundStyle(Color.primary)
                        .disabled(viewModel.ringSetup.rings.isEmpty)
                } footer: {
                    Text("Keeps these rings, so you can use them on other alarms.")
                }
            } else {
                Section("Rings at") {
                    RingTimesGrid(upBy: viewModel.upBy, rings: viewModel.ringSetup.rings.minutesBefore)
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
