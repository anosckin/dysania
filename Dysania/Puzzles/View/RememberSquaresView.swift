import SwiftUI

struct RememberSquaresView: View {
    private enum Phase {
        case showing
        case hidden
        case picking
    }

    @Environment(\.puzzleSize) private var size
    @State private var phase = Phase.showing
    @State private var picked: Set<Int> = []

    let puzzle: RememberSquares
    let number: Int
    let round: PuzzleRound

    private let tasks = [String(localized: "Remember these squares."), String(localized: "Tap the same five squares.")]

    var body: some View {
        PuzzleLayout(task: Text(phase == .picking ? tasks[1] : tasks[0]), otherTasks: tasks, round: round) {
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
            if phase == .picking {
                PuzzleButton(title: String(localized: "Check"), isEnabled: picked.count == RememberSquares.count, action: check)
            } else {
                PuzzleButton(title: String(localized: "Hide Them"), isEnabled: phase == .showing, action: hide)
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
                    if round.isWrong, picked.contains(index), !isLit {
                        Image(systemName: "xmark")
                            .font(.system(size: 26 * size.scale))
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        // Disabled, it would fade.
        .allowsHitTesting(phase == .picking && round.phase == .solving)
        .animation(.default, value: isLit)
        .accessibilityLabel("Row \(index / RememberSquares.side + 1), column \(index % RememberSquares.side + 1)")
        .accessibilityAddTraits(isLit ? .isSelected : [])
    }

    private func isLit(_ index: Int) -> Bool {
        if round.isWrong { return puzzle.squares.contains(index) }
        switch phase {
        case .showing: return puzzle.squares.contains(index)
        case .hidden: return false
        case .picking: return picked.contains(index)
        }
    }

    private func pick(_ index: Int) {
        guard phase == .picking, round.phase == .solving else { return }
        if picked.contains(index) {
            picked.remove(index)
        } else if picked.count < RememberSquares.count {
            picked.insert(index)
        }
    }

    private func hide() {
        guard phase == .showing else { return }
        phase = .hidden
        Task {
            try? await Task.sleep(for: .seconds(1))
            phase = .picking
        }
    }

    private func check() {
        Task {
            if puzzle.isRight(picked) {
                await round.solve(number)
            } else {
                await round.miss(number, String(localized: "It was the red ones."))
            }
        }
    }
}
