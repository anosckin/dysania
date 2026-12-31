import SwiftUI

struct NumbersAndLettersView: View {
    @Environment(\.puzzleSize) private var size
    @State private var puzzle: NumbersAndLetters
    /// Shakes the circle that was wrong.
    @State private var wrong: Int?
    @State private var shakes = 0

    let number: Int
    let round: PuzzleRound

    init(puzzle: NumbersAndLetters, number: Int, round: PuzzleRound) {
        _puzzle = State(wrappedValue: puzzle)
        self.number = number
        self.round = round
    }

    var body: some View {
        PuzzleLayout(task: Text("Tap them in this order."), round: round) {
            order
        } board: {
            ZStack {
                ForEach(puzzle.circles.indices, id: \.self, content: circle)
            }
            .frame(width: size.area.width, height: size.area.height)
        } action: {
            EmptyView()
        }
        .animation(.default, value: puzzle.done)
    }

    /// Always all of it. Without it there's no telling what comes next.
    private var order: some View {
        HStack(spacing: 0) {
            ForEach(puzzle.circles.indices, id: \.self) { index in
                if index > 0 { Spacer(minLength: 2) }
                Text(verbatim: puzzle.circles[index].text)
                    .padding(.bottom, 4)
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(.tint)
                            .frame(height: 3)
                            .opacity(index == puzzle.done ? 1 : 0)
                    }
                    .opacity(index < puzzle.done ? 0.3 : 1)
            }
        }
        .font(.system(size: (size.isSideways ? 19 : 23) * size.scale, weight: .semibold).monospacedDigit())
        .lineLimit(1)
        .padding(.bottom, 12 * size.scale)
        .accessibilityElement()
        .accessibilityLabel("Order")
        .accessibilityValue(puzzle.circles.dropFirst(puzzle.done).map(\.text).joined(separator: ", "))
    }

    private func circle(_ index: Int) -> some View {
        let circle = puzzle.circles[index]
        let isDone = index < puzzle.done

        return Button {
            tap(index)
        } label: {
            Text(verbatim: circle.text)
                .font(.system(size: 30 * size.scale, weight: .semibold))
                .frame(width: diameter, height: diameter)
                .overlay { Circle().strokeBorder(.tertiary, lineWidth: 2) }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .opacity(isDone ? 0.25 : 1)
        .modifier(Shake(count: wrong == index ? CGFloat(shakes) : 0))
        .position(position(of: circle))
        .accessibilityHidden(isDone)
    }

    private var diameter: CGFloat {
        (size.isSideways ? 64 : 72) * size.scale
    }

    /// The places are three across, or four when it's on its side.
    private func position(of circle: NumbersAndLetters.Circle) -> CGPoint {
        let columns = size.isSideways ? 4 : 3
        let rows = NumbersAndLetters.places / columns
        let place = CGSize(width: size.area.width / CGFloat(columns), height: size.area.height / CGFloat(rows))
        // As far as it can move without touching the next one.
        let room = CGSize(width: (place.width - diameter) / 2 - 2, height: (place.height - diameter) / 2 - 2)
        return CGPoint(
            x: (CGFloat(circle.place % columns) + 0.5) * place.width + circle.nudge.x * room.width,
            y: (CGFloat(circle.place / columns) + 0.5) * place.height + circle.nudge.y * room.height
        )
    }

    private func tap(_ index: Int) {
        guard round.phase == .solving else { return }
        switch puzzle.tap(index) {
        case .right:
            round.say(number, nil)
        case .last:
            Task { await round.solve(number) }
        case .wrong:
            round.slip(number, String(localized: "Not \(puzzle.circles[index].text). \(puzzle.circles[puzzle.done].text) is next."))
            wrong = index
            shakes = 0
            withAnimation(.linear(duration: 0.35)) { shakes = 1 }
        case .ignored:
            break
        }
    }
}

private struct Shake: GeometryEffect {
    var count: CGFloat

    var animatableData: CGFloat {
        get { count }
        set { count = newValue }
    }

    func effectValue(size _: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 7 * sin(count * .pi * 4), y: 0))
    }
}
