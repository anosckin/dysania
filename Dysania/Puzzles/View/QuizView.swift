import SwiftUI

/// What it takes to end the alarms that have started ringing.
struct QuizView: View {
    @State private var viewModel = QuizViewModel()

    let onStopped: () -> Void
    let onClose: () -> Void

    var body: some View {
        @Bindable var viewModel = viewModel

        NavigationStack {
            Group {
                switch viewModel.viewState {
                case .idle, .loading:
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case let .loaded(round):
                    content(round)
                case let .error(error):
                    ErrorStateView(error: error)
                }
            }
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                if !isDone {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Not Now", action: onClose)
                    }
                    .flat()
                    ToolbarItem(placement: .principal) { title }
                }
            }
        }
        .animation(.default, value: viewModel.step)
        .errorAlert($viewModel.alertError)
        .onChange(of: isDone) { _, isDone in
            if isDone { onStopped() }
        }
        .task { await viewModel.setup() }
    }

    private var isDone: Bool {
        if case .done = viewModel.step { return true }
        return false
    }

    private var title: some View {
        TimelineView(.everyMinute) { context in
            PuzzleTitle(
                title: viewModel.step == .solving ? String(localized: "\(viewModel.left) to solve") : String(localized: "All solved"),
                subtitle: viewModel.ringsLeftText(at: context.date)
            )
        }
    }

    @ViewBuilder
    private func content(_ round: PuzzleRound) -> some View {
        switch viewModel.step {
        case .solving:
            PuzzleView(round: round)
        case .stillRinging:
            PuzzleEnd(
                title: String(localized: "You Solved Them All"),
                text: String(localized: "The rings are still on."),
                button: String(localized: "Stop the Rings")
            ) {
                Task { await viewModel.stopRings() }
            }
        case let .done(nextRing):
            PuzzleEnd(
                title: String(localized: "The Rings Are Off"),
                text: viewModel.nextRingText(nextRing),
                button: String(localized: "Done"),
                action: onClose
            )
        }
    }
}

/// Two lines in the bar: what's left and what that is for.
struct PuzzleTitle: View {
    let title: String
    let subtitle: String?

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.headline)
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .monospacedDigit()
        .contentTransition(.numericText())
        .animation(.default, value: title)
        .animation(.default, value: subtitle)
        .accessibilityElement(children: .combine)
    }
}

/// After the last puzzle. The button is where the puzzles had theirs.
struct PuzzleEnd: View {
    let title: String
    let text: String
    let button: String
    let action: () -> Void

    var body: some View {
        GeometryReader { proxy in
            VStack(alignment: .leading, spacing: 24) {
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.largeTitle.bold())
                    Text(text)
                        .font(.title3)
                }
                PuzzleButton(title: button, action: action)
                if PuzzleSize(fitting: proxy.size).isCentered { Spacer(minLength: 0) }
            }
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
        .transition(.opacity)
    }
}
