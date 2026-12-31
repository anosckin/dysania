import SwiftUI

struct WhichSideView: View {
    @Environment(\.puzzleSize) private var size
    @State private var puzzle: WhichSide
    /// Between two circles there's nothing to see, and nothing to tap.
    @State private var isShowing = false

    let number: Int
    let round: PuzzleRound

    init(puzzle: WhichSide, number: Int, round: PuzzleRound) {
        _puzzle = State(wrappedValue: puzzle)
        self.number = number
        self.round = round
    }

    var body: some View {
        PuzzleLayout(task: Text("\(rule(isFilled: true))\n\(rule(isFilled: false))"), round: round, keepsTask: true) {
            EmptyView()
        } board: {
            HStack(spacing: 0) {
                side(.left)
                Rectangle()
                    .fill(.tertiary)
                    .frame(width: 1)
                side(.right)
            }
            // Without a height, the sides take all there is.
            .frame(
                width: size.area.width,
                height: size.spareHeight == nil ? size.area.height * (size.isSideways ? 1 : 0.9) : nil
            )
        } action: {
            Text(puzzle.done == 0 ? String(localized: "\(WhichSide.count) in a row") : String(localized: "\(puzzle.done) of \(WhichSide.count) in a row"))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
                .animation(.default, value: puzzle.done)
        }
        .task(id: puzzle.done) {
            // Not always as long, so it can't be tapped to a beat.
            try? await Task.sleep(for: .milliseconds(.random(in: 260 ... 520)))
            if round.phase == .solving { isShowing = true }
        }
    }

    private func rule(isFilled: Bool) -> Text {
        let circle = Text(Image(systemName: isFilled ? "circle.fill" : "circle"))
            .accessibilityLabel(circleName(isFilled: isFilled))
        return isFilled == puzzle.tapsFilled ? Text("\(circle)  Tap it.") : Text("\(circle)  Tap the other side.")
    }

    private func circleName(isFilled: Bool) -> String {
        isFilled ? String(localized: "Filled circle") : String(localized: "Empty circle")
    }

    private func side(_ side: WhichSide.Side) -> some View {
        let isHere = isShowing && puzzle.step.side == side

        return Button {
            tap(side)
        } label: {
            ZStack {
                Color.clear
                if isHere {
                    circle
                        .frame(width: 124 * size.scale, height: 124 * size.scale)
                        .transition(.opacity)
                }
                if round.isWrong, puzzle.answer == side {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(lineWidth: 3)
                        .padding(12)
                        .transition(.opacity)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.12), value: isShowing)
        .animation(.default, value: round.isWrong)
        .accessibilityLabel(side == .left ? String(localized: "Left") : String(localized: "Right"))
        .accessibilityValue(isHere ? circleName(isFilled: puzzle.step.isFilled) : "")
    }

    @ViewBuilder
    private var circle: some View {
        if puzzle.step.isFilled {
            Circle().fill(.primary)
        } else {
            Circle().strokeBorder(lineWidth: 9 * size.scale)
        }
    }

    private func tap(_ side: WhichSide.Side) {
        guard isShowing, round.phase == .solving else { return }
        switch puzzle.tap(side) {
        case .right:
            isShowing = false
        case .last:
            Task { await round.solve(number) }
        case .wrong:
            Task { await round.miss(number, String(localized: "It was this side. Start over.")) }
        }
    }
}
