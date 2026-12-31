import SwiftUI

struct OneLineView: View {
    @Environment(\.puzzleSize) private var size
    @State private var puzzle: OneLine
    /// The finger is on the end of the line. A touch anywhere else does nothing.
    @State private var isHolding = false

    let number: Int
    let round: PuzzleRound

    init(puzzle: OneLine, number: Int, round: PuzzleRound) {
        _puzzle = State(wrappedValue: puzzle)
        self.number = number
        self.round = round
    }

    var body: some View {
        PuzzleLayout(task: Text("Connect 1 to \(OneLine.numberCount) in order.\nFill every square."), round: round) {
            EmptyView()
        } board: {
            board
                .frame(width: size.square, height: size.square)
                .contentShape(.rect)
                .gesture(drag)
                .accessibilityElement()
                .accessibilityLabel("\(OneLine.side) by \(OneLine.side) squares")
                .frame(maxHeight: size.spareHeight)
        } action: {
            PuzzleButton(
                title: String(localized: "Reset"),
                // Together with the message, or it flashes while drawing fast.
                isSolid: puzzle.isStuck && round.message != nil,
                isEnabled: puzzle.isStarted && round.phase == .solving,
                action: reset
            )
        }
    }

    private var side: CGFloat {
        size.square / CGFloat(OneLine.side)
    }

    private var board: some View {
        ZStack {
            Path { path in
                for index in 0 ... OneLine.side {
                    let offset = CGFloat(index) * side
                    path.move(to: CGPoint(x: 0, y: offset))
                    path.addLine(to: CGPoint(x: size.square, y: offset))
                    path.move(to: CGPoint(x: offset, y: 0))
                    path.addLine(to: CGPoint(x: offset, y: size.square))
                }
            }
            .stroke(.tertiary, lineWidth: 1.5)

            Path { path in
                path.addLines(puzzle.line.map(center))
            }
            // Both ends are under a circle. Round ends would show as a thin red edge around it.
            .stroke(.tint, style: StrokeStyle(lineWidth: side * 0.42, lineJoin: .round))

            Circle()
                .fill(.primary)
                .frame(width: side * 0.42)
                .position(center(of: puzzle.end))

            ForEach(puzzle.numbers.indices, id: \.self, content: number)
        }
    }

    private func number(_ index: Int) -> some View {
        let square = puzzle.numbers[index]
        let isDone = puzzle.line.contains(square)

        return Text(verbatim: "\(index + 1)")
            .font(.system(size: side * 0.32, weight: .semibold))
            .foregroundStyle(isDone ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
            .frame(width: side * 0.6, height: side * 0.6)
            .background {
                Circle().fill(isDone ? AnyShapeStyle(.primary) : AnyShapeStyle(.background))
            }
            .overlay {
                Circle().strokeBorder(.primary, lineWidth: 2)
            }
            .position(center(of: square))
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if !isHolding {
                    let end = center(of: puzzle.end)
                    isHolding = hypot(value.startLocation.x - end.x, value.startLocation.y - end.y) < side * 1.3
                }
                guard isHolding, round.phase == .solving, let square = square(at: value.location) else { return }
                switch puzzle.drag(to: square) {
                case .last:
                    Task { await round.solve(number) }
                case let .tooSoon(first, then) where !puzzle.isStuck:
                    round.hint(number, String(localized: "\(first) comes before \(then)."))
                // Back on the end of the line, away from what was in the way, counts too.
                case .ignored where square != puzzle.end:
                    break
                default:
                    round.hint(number, puzzle.isStuck ? stuckText : nil)
                }
            }
            .onEnded { _ in isHolding = false }
    }

    private var stuckText: String {
        puzzle.emptyCount == 1
            ? String(localized: "1 square is still empty.")
            : String(localized: "\(puzzle.emptyCount) squares are still empty.")
    }

    private func reset() {
        withAnimation { puzzle.reset() }
        round.say(number, nil)
    }

    private func center(of square: Int) -> CGPoint {
        CGPoint(
            x: (CGFloat(square % OneLine.side) + 0.5) * side,
            y: (CGFloat(square / OneLine.side) + 0.5) * side
        )
    }

    private func square(at point: CGPoint) -> Int? {
        guard point.x >= 0, point.y >= 0, point.x < size.square, point.y < size.square else { return nil }
        return Int(point.y / side) * OneLine.side + Int(point.x / side)
    }
}
