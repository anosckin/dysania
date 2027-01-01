import SwiftUI

struct RememberSquaresView: View {
    @Environment(\.puzzleSize) private var size
    @State private var puzzle: RememberSquares

    let number: Int
    let round: PuzzleRound

    init(puzzle: RememberSquares, number: Int, round: PuzzleRound) {
        _puzzle = State(wrappedValue: puzzle)
        self.number = number
        self.round = round
    }

    private let tasks = [String(localized: "Remember these squares."), String(localized: "Tap the same five squares.")]

    var body: some View {
        PuzzleLayout(task: Text(round.memory == .asked ? tasks[1] : tasks[0]), otherTasks: tasks, round: round) {
            EmptyView()
        } board: {
            Grid(horizontalSpacing: 10 * size.scale, verticalSpacing: 10 * size.scale) {
                ForEach(0 ..< RememberSquares.side, id: \.self) { row in
                    GridRow {
                        ForEach(0 ..< RememberSquares.side, id: \.self) { column in
                            square(row * RememberSquares.side + column)
                        }
                    }
                }
            }
            .frame(width: size.square, height: size.square)
            .frame(maxHeight: size.spareHeight)
        } action: {
            if round.memory == .asked {
                PuzzleButton(title: String(localized: "Check"), isEnabled: puzzle.isFull, action: check)
            } else {
                PuzzleButton(title: String(localized: "Hide Them"), isEnabled: round.memory == .showing, action: hide)
            }
        }
    }

    private func square(_ index: Int) -> some View {
        let isLit = isLit(index)
        let shape = RoundedRectangle(cornerRadius: 12)

        return Button {
            pick(index)
        } label: {
            shape
                .fill(.tint)
                .opacity(isLit ? 1 : 0)
                .overlay { shape.strokeBorder(isLit ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary), lineWidth: 2) }
                .overlay {
                    // Picked, but it wasn't one of them.
                    if round.isWrong, puzzle.picked.contains(index), !isLit {
                        Image(systemName: "xmark")
                            .font(.system(size: 26 * size.scale))
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        // Disabled, it would fade.
        .allowsHitTesting(round.memory == .asked && round.phase == .solving)
        .animation(.default, value: isLit)
        .accessibilityLabel("Row \(index / RememberSquares.side + 1), column \(index % RememberSquares.side + 1)")
        .accessibilityAddTraits(isLit ? .isSelected : [])
    }

    private func isLit(_ index: Int) -> Bool {
        if round.isWrong { return puzzle.squares.contains(index) }
        switch round.memory {
        case .showing: return puzzle.squares.contains(index)
        case .hidden: return false
        case .asked: return puzzle.picked.contains(index)
        }
    }

    private func pick(_ index: Int) {
        guard round.memory == .asked, round.phase == .solving else { return }
        puzzle.pick(index)
    }

    private func hide() {
        Task { await round.hide(number, for: RememberSquares.hiddenFor) }
    }

    private func check() {
        Task {
            if puzzle.isRight {
                await round.solve(number)
            } else {
                await round.miss(number, String(localized: "It was the red ones."))
            }
        }
    }
}
