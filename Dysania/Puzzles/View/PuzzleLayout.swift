import SwiftUI

/// What every puzzle looks like: what to do, what went wrong, the puzzle and one button.
/// Each has a place of its own, so nothing moves or disappears after a mistake.
struct PuzzleLayout<Detail: View, Board: View, Action: View>: View {
    @Environment(\.puzzleSize) private var size
    @ScaledMetric(relativeTo: .title) private var taskSize: CGFloat = 28
    @ScaledMetric(relativeTo: .body) private var messageSize: CGFloat = 17

    let task: Text
    /// What it says at another moment. The longest one decides how much room there is.
    var otherTasks: [String] = []
    let round: PuzzleRound
    /// After a mistake there's nothing to do but look, so what to do fades. A rule that's
    /// needed again right after doesn't.
    var keepsTask = false
    /// Belongs to what to do, like the numbers to remember.
    @ViewBuilder let detail: Detail
    @ViewBuilder let board: Board
    /// Takes the place of the button after a mistake: "Next".
    @ViewBuilder let action: Action

    var body: some View {
        if size.isSideways {
            HStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 0) {
                    words
                    detail
                    Spacer(minLength: 0)
                    button
                }
                .frame(maxWidth: 300 * size.scale)
                Spacer(minLength: 0)
                board
            }
            .padding(.bottom, 8)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                // Only what the puzzle has no use for, so what to do is on top if it can be.
                Spacer(minLength: 8)
                    .layoutPriority(-1)
                words
                detail
                board
                    .frame(width: size.width)
                button
                    .padding(.top, 16)
                if size.isCentered {
                    Spacer(minLength: 0)
                        .layoutPriority(-1)
                }
            }
            .frame(width: size.width)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 8)
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .topLeading) {
                ForEach(otherTasks, id: \.self) { Text($0).hidden() }
                task
                    .contentTransition(.opacity)
                    .opacity(round.isWrong && !keepsTask ? 0.3 : 1)
                    .accessibilityAddTraits(.isHeader)
            }
            .font(.system(size: taskSize * (size.isSideways ? 0.86 : 1) * size.scale, weight: .semibold))
            .fixedSize(horizontal: false, vertical: true)
            // Always one line high, with the message on top of it. Whatever it says, and
            // however large the text is, the rest stays where it is.
            Text(verbatim: " ")
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
                .overlay(alignment: .leading) {
                    Text(round.message ?? " ")
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .contentTransition(.opacity)
                        .accessibilityHidden(round.message == nil)
                }
                .font(.system(size: messageSize * size.scale))
        }
        .padding(.bottom, 14 * size.scale)
        .animation(.default, value: round.message)
        .animation(.default, value: round.isWrong)
        .onChange(of: round.message) { _, message in
            if let message { AccessibilityNotification.Announcement(message).post() }
        }
    }

    private var button: some View {
        ZStack {
            // As tall as a button, also when there is none.
            PuzzleButton(title: String(localized: " ")) {}
                .hidden()
            if case let .wrong(canGoOn) = round.phase {
                PuzzleButton(title: String(localized: "Next"), isEnabled: canGoOn, action: round.next)
            } else {
                action
            }
        }
        .frame(maxWidth: .infinity, minHeight: 52)
    }
}

/// The one thing to do. The next button comes up in the same place, so right after that
/// a tap that was meant for the last one does nothing.
struct PuzzleButton: View {
    let title: String
    var isSolid = true
    var isEnabled = true
    let action: () -> Void

    @State private var appeared = Date.now

    var body: some View {
        // Not a `Group`. That would count as new each time it goes from plain to solid.
        ZStack {
            if isSolid {
                button.buttonStyle(SolidButtonStyle())
            } else {
                button.buttonStyle(.plain).font(.headline)
            }
        }
        .disabled(!isEnabled)
        .animation(.default, value: isEnabled)
        .onAppear { appeared = .now }
        .onChange(of: title) { appeared = .now }
    }

    private var button: some View {
        Button {
            guard Date.now.timeIntervalSince(appeared) > 0.45 else { return }
            action()
        } label: {
            Text(title)
                // The solid one brings its own.
                .padding(.vertical, isSolid ? 0 : 14)
                .frame(maxWidth: .infinity)
                .contentShape(.rect)
        }
    }
}
