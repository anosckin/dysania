import SwiftUI

/// The configs in Settings.
struct ConfigSection: View {
    let viewModel: SettingsViewModel

    var body: some View {
        Section {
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
            SettingsHeader(title: String(localized: "Configs"), text: String(localized: "Rings you can use on any alarm."))
        }
    }

    private func row(_ config: RingConfig) -> some View {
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
        return rings.count == 1 ? String(localized: "1 ring · \(first)") : String(localized: "\(rings.count) rings · First \(first)")
    }
}
