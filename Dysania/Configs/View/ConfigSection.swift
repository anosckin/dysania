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
            Picker(
                "New Alarms",
                selection: Binding(get: { viewModel.newAlarmPlan }, set: { plan in Task { await viewModel.setNewAlarmPlan(plan) } })
            ) {
                ForEach(viewModel.newAlarmPlans, id: \.self) { plan in
                    Text(verbatim: viewModel.name(of: plan)).tag(plan)
                }
            }
            .tint(.secondary)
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
        let row = VStack(alignment: .leading, spacing: 2) {
            Text(severity.name)
            Text(ringsText(severity.rings))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        if severity.canBeRemoved {
            Button {
                viewModel.presentEdit(severity)
            } label: {
                row.contentShape(.rect)
            }
            .buttonStyle(.plain)
                .swipeActions(edge: .trailing) {
                    // Not destructive here, for the same reason as below.
                    deleteButton(severity)
                        .tint(.red)
                }
                .contextMenu {
                    deleteButton(severity, role: .destructive)
                }
        } else {
            row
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
            VStack(alignment: .leading, spacing: 2) {
                Text(config.name)
                Text(ringsText(config.rings))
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
