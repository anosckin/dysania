import SwiftUI

/// The configs in Settings.
struct ConfigSection: View {
    let viewModel: SettingsViewModel

    var body: some View {
        Section {
            ForEach(viewModel.standards, id: \.self, content: row)
            ForEach(viewModel.configs, content: row)
            Button {
                viewModel.presentNewConfig()
            } label: {
                Label("Add Config", systemImage: "plus")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        } header: {
            SettingsHeader(
                title: String(localized: "Configs"),
                text: String(localized: "Rings you can use on any alarm.")
            )
        }
    }

    /// A built-in one. Standard's rings are fixed, so there's nothing to open.
    @ViewBuilder
    private func row(_ severity: Severity) -> some View {
        let row = label(name: severity.name, rings: severity.rings, plan: .severity(severity))

        if severity.canBeRemoved {
            Button {
                viewModel.presentEdit(severity)
            } label: {
                row
            }
            .buttonStyle(.plain)
            .swipeActions(edge: .trailing) {
                // Not destructive here, for the same reason as below.
                deleteButton(severity)
                    .tint(.red)
            }
            .contextMenu {
                editButton { viewModel.presentEdit(severity) }
                newAlarmsButton(.severity(severity))
                deleteButton(severity, role: .destructive)
            }
        } else {
            row.contextMenu {
                newAlarmsButton(.severity(severity))
            }
        }
    }

    /// With a mark on the one that new alarms start with.
    private func label(name: String, rings: [Int], plan: RingPlan) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                Text(ringsText(rings))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if plan == viewModel.newAlarmPlan {
                Image(systemName: "checkmark")
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.accentColor)
                    .accessibilityLabel("Used for new alarms")
                    .transition(.opacity)
            }
        }
        .contentShape(.rect)
    }

    private func editButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label("Edit", systemImage: "pencil")
        }
    }

    /// Not on the one that's it already. To take it back, another one is picked.
    @ViewBuilder
    private func newAlarmsButton(_ plan: RingPlan) -> some View {
        if plan != viewModel.newAlarmPlan {
            Button {
                Task { await viewModel.setNewAlarmPlan(plan) }
            } label: {
                Label("Use for New Alarms", systemImage: "checkmark")
            }
        }
    }

    private func deleteButton(_ severity: Severity, role: ButtonRole? = nil) -> some View {
        Button(role: role) {
            Task { await viewModel.remove(severity) }
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    private func row(_ config: RingConfig) -> some View {
        Button {
            viewModel.presentEdit(id: config.id)
        } label: {
            label(name: config.name, rings: config.rings, plan: .config(id: config.id))
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing) {
            // Not destructive here: that hides the row before it's deleted, and
            // deleting can be refused.
            deleteButton(config)
                .tint(.red)
        }
        .contextMenu {
            editButton { viewModel.presentEdit(id: config.id) }
            newAlarmsButton(.config(id: config.id))
            deleteButton(config, role: .destructive)
        }
    }

    private func deleteButton(_ config: RingConfig, role: ButtonRole? = nil) -> some View {
        Button(role: role) {
            Task { await viewModel.delete(config) }
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }
}

private func ringsText(_ rings: [Int]) -> String {
    let first = DraftRing(minutesBefore: rings.first ?? 0).leadText
    return rings.count == 1 ? String(localized: "1 ring · \(first)") : String(localized: "\(rings.count) rings · First \(first)")
}
