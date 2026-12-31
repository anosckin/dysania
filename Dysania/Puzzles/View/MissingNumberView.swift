import SwiftUI

struct MissingNumberView: View {
    @Environment(\.puzzleSize) private var size
    @State private var digits: [Int] = []

    let puzzle: MissingNumber
    let number: Int
    let round: PuzzleRound

    var body: some View {
        PuzzleLayout(task: Text("Find the missing number."), round: round) {
            equation
        } board: {
            NumberPad(digits: $digits, limit: 2, isEnabled: round.phase == .solving) {
                round.isWrong ? round.next() : check()
            }
        } action: {
            PuzzleButton(title: String(localized: "Check"), isEnabled: !digits.isEmpty, action: check)
        }
    }

    private var equation: some View {
        HStack(spacing: 8 * size.scale) {
            Text(verbatim: "\(puzzle.factor) ×")
            NumberSlot(text: round.isWrong ? "\(puzzle.answer)" : digits.map(String.init).joined(), look: round.isWrong ? .answer : .next)
                .frame(width: 62 * size.scale)
            Text(verbatim: "+ \(puzzle.addend) = \(puzzle.total)")
        }
        .font(.system(size: (size.isSideways ? 36 : 44) * size.scale, weight: .light).monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .padding(.bottom, 18 * size.scale)
        .accessibilityElement()
        .accessibilityLabel("\(puzzle.factor) times what, plus \(puzzle.addend), is \(puzzle.total)?")
        .accessibilityValue(digits.map(String.init).joined())
        .frame(maxHeight: size.spareHeight)
    }

    private func check() {
        guard !digits.isEmpty else { return }
        let typed = digits.reduce(0) { $0 * 10 + $1 }
        Task {
            if puzzle.isRight(typed) {
                await round.solve(number)
            } else {
                await round.miss(number, String(localized: "It was \(puzzle.answer), not \(typed)."), typed: typed)
            }
        }
    }
}
