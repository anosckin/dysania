import SwiftUI

struct MovingDotsView: View {
    @Environment(\.puzzleSize) private var size
    @State private var puzzle: MovingDots

    let number: Int
    let round: PuzzleRound

    init(puzzle: MovingDots, number: Int, round: PuzzleRound) {
        _puzzle = State(wrappedValue: puzzle)
        self.number = number
        self.round = round
    }

    private let tasks = [String(localized: "Follow the three red dots."), String(localized: "Tap the three that were red.")]

    var body: some View {
        PuzzleLayout(task: Text(puzzle.phase == .picking ? tasks[1] : tasks[0]), otherTasks: tasks, round: round) {
            EmptyView()
        } board: {
            TimelineView(.animation(paused: puzzle.phase != .moving)) { context in
                ZStack {
                    ForEach(puzzle.dots.indices, id: \.self, content: dot)
                }
                .onChange(of: context.date) { last, now in
                    puzzle.move(for: now.timeIntervalSince(last))
                }
            }
            .frame(width: size.area.width, height: size.area.height)
        } action: {
            switch puzzle.phase {
            case .showing: PuzzleButton(title: String(localized: "Start")) { puzzle.start() }
            case .moving: EmptyView()
            case .picking: PuzzleButton(title: String(localized: "Check"), isEnabled: puzzle.isFull, action: check)
            }
        }
        .onChange(of: size.room, initial: true) { puzzle.fit(size.room) }
    }

    private func dot(_ index: Int) -> some View {
        let position = puzzle.dots[index].position
        let isRed = isRed(index)
        let diameter = MovingDots.radius * 2 * size.scale

        return Button {
            pick(index)
        } label: {
            Circle()
                .fill(isRed ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .frame(width: diameter, height: diameter)
                .padding(4 * size.scale)
                .overlay {
                    // Also a ring, for anyone who doesn't see red.
                    Circle()
                        .strokeBorder(.tint, lineWidth: 2.5)
                        .opacity(isRed ? 1 : 0)
                }
                .overlay {
                    if round.isWrong, puzzle.picked.contains(index), !isRed {
                        Image(systemName: "xmark")
                            .font(.system(size: 18 * size.scale, weight: .heavy))
                            .foregroundStyle(.background)
                    }
                }
                // Easier to hit than it looks. They're far enough apart.
                .padding(6 * size.scale)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .animation(.default, value: isRed)
        .position(x: position.x * size.scale, y: position.y * size.scale)
        .accessibilityLabel("Dot")
        .accessibilityAddTraits(isRed ? .isSelected : [])
    }

    private func isRed(_ index: Int) -> Bool {
        if round.isWrong { return puzzle.red.contains(index) }
        return switch puzzle.phase {
        case .showing: puzzle.red.contains(index)
        case .moving: false
        case .picking: puzzle.picked.contains(index)
        }
    }

    private func pick(_ index: Int) {
        guard round.phase == .solving else { return }
        puzzle.pick(index)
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
