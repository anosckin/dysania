import SwiftUI

/// For trying things out. Not translated: only a copy put on the device from Xcode shows it.
struct DebugView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel = DebugViewModel()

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
            .navigationTitle(Text(verbatim: "Debug"))
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .errorAlert($viewModel.alertError)
        .task { await viewModel.setup() }
    }

    private var form: some View {
        Form {
            Section {
                LabeledContent {
                    Text(verbatim: viewModel.isSiriTipShowing ? "Yes" : "No")
                } label: {
                    Text(verbatim: "Shows in Add Alarm")
                }
                LabeledContent {
                    Text(verbatim: viewModel.siriTip.closedAt?.formatted(date: .abbreviated, time: .shortened) ?? "Never")
                } label: {
                    Text(verbatim: "Closed")
                }
                button("Never Closed") { await viewModel.neverClosed() }
                button("Closed Just Now") { await viewModel.closedJustNow() }
                button("Closed Over a Week Ago") { await viewModel.closedOverAWeekAgo() }
                Toggle(isOn: Binding(get: { viewModel.siriTip.wasUsed }, set: { used in Task { await viewModel.setUsed(used) } })) {
                    Text(verbatim: "Siri Has Added an Alarm")
                }
                .tint(.accentColor)
            } header: {
                Text(verbatim: "Siri Tip")
            }
        }
        .animation(.default, value: viewModel.siriTip)
    }

    private func button(_ title: String, action: @escaping () async -> Void) -> some View {
        Button {
            Task { await action() }
        } label: {
            Text(verbatim: title)
        }
    }
}
