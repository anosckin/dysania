import SwiftUI

struct RememberNumbersView: View {
    @Environment(\.puzzleSize) private var size
    @State private var digits: [Int] = []

    let puzzle: RememberNumbers
    let number: Int
    let round: PuzzleRound

    var body: some View {
        PuzzleLayout(task: Text(phase == .asked ? tasks[1] : tasks[0]), otherTasks: tasks, round: round) {
            slots
        } board: {
            NumberPad(
                digits: $digits,
                limit: RememberNumbers.count,
                isEnabled: phase == .asked && round.phase == .solving
            ) {
                round.isWrong ? round.next() : phase == .showing ? hide() : check()
            }
            .opacity(phase == .asked ? 1 : 0)
            .animation(.default, value: phase)
        } action: {
            if phase == .asked {
                PuzzleButton(title: String(localized: "Check"), isEnabled: digits.count == RememberNumbers.count, action: check)
            } else {
                PuzzleButton(title: String(localized: "Hide Them"), isEnabled: phase == .showing, action: hide)
            }
        }
    }

    private var tasks: [String] {
        [
            String(localized: "Remember these numbers."),
            puzzle.order == .backwards ? String(localized: "Type them backwards.") : String(localized: "Type them low to high.")
        ]
    }

    private var slots: some View {
        HStack(spacing: 10 * size.scale) {
            ForEach(0 ..< RememberNumbers.count, id: \.self) { index in
                NumberSlot(text: text(at: index), look: look(at: index))
            }
        }
        .font(.system(size: 50 * size.scale, weight: .light).monospacedDigit())
        .padding(.bottom, 20 * size.scale)
        .accessibilityElement()
        .accessibilityLabel(phase == .asked ? String(localized: "Typed") : String(localized: "Numbers"))
        .accessibilityValue((0 ..< RememberNumbers.count).map(text).joined(separator: " "))
    }

    private func text(_ numbers: [Int]) -> String {
        numbers.map(String.init).joined(separator: " ")
    }

    private func text(at index: Int) -> String {
        if round.isWrong { return "\(puzzle.answer[index])" }
        switch phase {
        case .showing: return "\(puzzle.numbers[index])"
        case .hidden: return ""
        case .asked: return index < digits.count ? "\(digits[index])" : ""
        }
    }

    private func look(at index: Int) -> NumberSlot.Look {
        if round.isWrong { return .answer }
        guard phase == .asked else { return .filled }
        return index == digits.count ? .next : index < digits.count ? .filled : .empty
    }

    private var phase: PuzzleRound.Memory {
        round.memory
    }

    private func hide() {
        Task { await round.hide(number, for: RememberNumbers.hiddenFor) }
    }

    private func check() {
        guard phase == .asked, digits.count == RememberNumbers.count else { return }
        Task {
            if puzzle.isRight(digits) {
                await round.solve(number)
            } else {
                await round.miss(number, String(localized: "It was \(text(puzzle.answer)), not \(text(digits))."))
            }
        }
    }
}
