import SwiftUI

/// The puzzle of a round, as large as fits. A new one slides in after each.
struct PuzzleView: View {
    let round: PuzzleRound

    var body: some View {
        GeometryReader { proxy in
            puzzle
                .environment(\.puzzleSize, PuzzleSize(fitting: proxy.size))
                .frame(width: proxy.size.width, height: proxy.size.height)
                .id(round.number)
                .transition(.asymmetric(
                    insertion: .offset(y: 24).combined(with: .opacity),
                    removal: .offset(y: -24).combined(with: .opacity)
                ))
        }
        .padding(.horizontal)
        .animation(.default, value: round.number)
        .sensoryFeedback(.success, trigger: round.rights)
        .sensoryFeedback(.error, trigger: round.mistakes)
        // Larger than this, the words push the puzzle off the screen.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    @ViewBuilder
    private var puzzle: some View {
        switch round.puzzle {
        case let .missingNumber(puzzle): MissingNumberView(puzzle: puzzle, number: round.number, round: round)
        case let .movingDots(puzzle): MovingDotsView(puzzle: puzzle, number: round.number, round: round)
        case let .rememberNumbers(puzzle): RememberNumbersView(puzzle: puzzle, number: round.number, round: round)
        case let .numbersAndLetters(puzzle): NumbersAndLettersView(puzzle: puzzle, number: round.number, round: round)
        case let .oneLine(puzzle): OneLineView(puzzle: puzzle, number: round.number, round: round)
        case let .whichSide(puzzle): WhichSideView(puzzle: puzzle, number: round.number, round: round)
        case let .rememberSquares(puzzle): RememberSquaresView(puzzle: puzzle, number: round.number, round: round)
        }
    }
}
