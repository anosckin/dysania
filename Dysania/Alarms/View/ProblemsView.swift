import SwiftUI
import UIKit

/// What it takes to end an alarm that has started ringing.
struct ProblemsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: ProblemsViewModel
    @FocusState private var isAnswering: Bool
    private let onStopped: () -> Void

    init(alarmId: UUID, onStopped: @escaping () -> Void) {
        self.onStopped = onStopped
        _viewModel = State(wrappedValue: ProblemsViewModel(alarmId: alarmId))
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
                    ScrollView {
                        Group {
                            if let problem = viewModel.problem {
                                question(problem)
                            } else {
                                Text("You solved them all.")
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                    }
                    // Above the keyboard, so large text can't push it out of sight.
                    .safeAreaInset(edge: .bottom) {
                        button
                            .padding()
                            .background(.background)
                    }
                case let .error(error):
                    ErrorStateView(error: error)
                }
            }
            .navigationTitle("Find x")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                .flat()
            }
        }
        .presentationBackground(.background)
        .errorAlert($viewModel.alertError)
        .task { await viewModel.setup() }
    }

    private func question(_ problem: LinearProblem) -> some View {
        @Bindable var viewModel = viewModel

        return VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 2) {
                if viewModel.count > 1 {
                    Text("Problem \(viewModel.number) of \(viewModel.count)")
                }
                Text(viewModel.isWrong ? "Not quite. Here's a new one." : "Solve it to stop the rest of the rings.")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 8) {
                Text("\(problem.slope)x + \(problem.intercept) = \(problem.y)")
                HStack {
                    Text("x =")
                    TextField("?", text: $viewModel.answer)
                        // On iPad the number pad is a bubble that covers the problem.
                        .keyboardType(UIDevice.current.userInterfaceIdiom == .pad ? .numbersAndPunctuation : .numberPad)
                        .focused($isAnswering)
                        .onSubmit(check)
                        .accessibilityLabel("x")
                }
            }
            .font(.largeTitle.monospacedDigit())
            .contentTransition(.numericText())
        }
        .animation(.default, value: problem)
        .onAppear { isAnswering = true }
    }

    private var button: some View {
        Group {
            if viewModel.problem != nil {
                Button("Check", action: check)
                    .disabled(!viewModel.canCheck)
                    .animation(.default, value: viewModel.canCheck)
            } else {
                Button("Stop the Rings") {
                    Task {
                        if await viewModel.stopRings() { finish() }
                    }
                }
            }
        }
        .buttonStyle(SolidButtonStyle())
    }

    private func finish() {
        onStopped()
        dismiss()
    }

    private func check() {
        Task {
            if await viewModel.check() { finish() }
            // Return on a hardware keyboard takes the focus away.
            isAnswering = true
        }
    }
}
