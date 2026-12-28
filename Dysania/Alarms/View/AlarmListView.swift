import SwiftUI

struct AlarmListView: View {
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel = AlarmListViewModel()

    var body: some View {
        @Bindable var viewModel = viewModel

        Group {
            switch viewModel.viewState {
            case .idle, .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loaded:
                if viewModel.alarms.isEmpty {
                    ContentUnavailableView(
                        "No Alarms Yet",
                        systemImage: "alarm",
                        description: Text("Use the + button to set the time you have to be up by.")
                    )
                } else {
                    alarmList
                }
            case let .error(error):
                ErrorStateView(error: error)
            }
        }
        .animation(.default, value: viewModel.alarms.map(\.id))
        .animation(.default, value: viewModel.isShowingVolumeTip)
        .navigationTitle("Alarms")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            // On its own side. With three on the right, the title isn't in the middle.
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    router.navigate(to: .puzzles)
                } label: {
                    Image(systemName: "puzzlepiece")
                }
                .accessibilityLabel("Puzzles")
            }
            .flat()

            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    router.navigate(to: .configs)
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .accessibilityLabel("Configs")

                Button {
                    viewModel.presentNewAlarm()
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add Alarm")
            }
            .flat()
        }
        .sheet(isPresented: $viewModel.isPresentingEditor, onDismiss: refresh) {
            AlarmEditorView(alarmId: viewModel.editingAlarmId)
        }
        .sheet(isPresented: $viewModel.isPresentingVolumeHelp) {
            VolumeHelpView()
        }
        .errorAlert($viewModel.alertError)
        .errorAlert($viewModel.permissionError) {
            OpenSettingsButton()
            Button("Not Now", role: .cancel) {}
        }
        .task { await viewModel.setup() }
        .onChange(of: scenePhase) { _, phase in
            // Back from Settings, maybe with alarms allowed.
            guard phase == .active else { return }
            refresh()
        }
    }

    private var alarmList: some View {
        // Keeps "Tomorrow" and the switches right as time passes.
        TimelineView(.everyMinute) { context in
            List {
                if viewModel.isBlocked(at: context.date) {
                    blockedRow
                }
                ForEach(viewModel.alarms) { alarm in
                    AlarmRow(
                        alarm: alarm,
                        planName: viewModel.planName(of: alarm),
                        now: context.date,
                        onEdit: { viewModel.presentEdit(alarm) },
                        onSwitch: { isOn in Task { await viewModel.setOn(isOn, alarm) } }
                    )
                    .swipeActions(edge: .trailing) {
                        // Not destructive here: that hides the row before it's deleted, and
                        // deleting can be refused.
                        deleteButton(alarm)
                            .tint(.red)
                    }
                    .contextMenu {
                        deleteButton(alarm, role: .destructive)
                    }
                }
                VolumeFooter(
                    isShowingTip: viewModel.isShowingVolumeTip,
                    // Immediate, so the steps open with the tap.
                    onHelp: { Task.immediate { await viewModel.presentVolumeHelp() } },
                    onCloseTip: { Task { await viewModel.closeVolumeTip() } }
                )
                .listRowSeparator(.hidden, edges: .bottom)
            }
            .listStyle(.plain)
            .frame(maxWidth: 700)
        }
    }

    private var blockedRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Dysania isn't allowed to ring")
                .font(.headline)
            Text("None of your alarms will go off until you allow alarms in Settings.")
                .foregroundStyle(.secondary)
            OpenSettingsButton()
                .buttonStyle(SolidButtonStyle())
        }
        .padding(.vertical, 8)
    }

    /// Immediate, so the screen doesn't come back with an old answer to whether
    /// iOS allows alarms.
    private func refresh() {
        Task.immediate { await viewModel.refresh() }
    }

    private func deleteButton(_ alarm: Alarm, role: ButtonRole? = nil) -> some View {
        Button(role: role) {
            Task { await viewModel.delete(alarm) }
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }
}

private struct AlarmRow: View {
    let alarm: Alarm
    let planName: String
    let now: Date
    let onEdit: () -> Void
    let onSwitch: (Bool) -> Void

    var body: some View {
        let isOn = alarm.isOn(at: now)
        let isActive = alarm.isActive(at: now)

        HStack {
            Button(action: onEdit) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(alarm.upBy.text)
                        .font(.largeTitle.monospacedDigit())
                        .foregroundStyle(isOn ? .primary : .secondary)
                    Text("\(planName) · \(alarm.daysText(at: now))")
                    Text(isActive ? "Locked until you're up" : alarm.ringsText)
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edits this alarm")

            Toggle("Up by \(alarm.upBy.text)", isOn: Binding(get: { isOn }, set: { onSwitch($0) }))
                .labelsHidden()
                .tint(.accentColor)
                .disabled(isActive)
                // The switch draws a little past its own edge, and the row cuts it off.
                .padding(.trailing, 4)
        }
        .padding(.vertical, 4)
        .animation(.default, value: isOn)
        .animation(.default, value: isActive)
    }
}
