@testable import Dysania
import Foundation
import Testing

/// Every puzzle is made at random, so these look at a lot of them.
struct PuzzlesTests {
    private static let many = 0 ..< 1000

    // MARK: - Missing Number

    @Test func aMissingNumberFitsInAClearHead() {
        for _ in Self.many {
            let puzzle = MissingNumber.random()
            #expect(puzzle.factor > 2 && puzzle.addend > 4 && puzzle.total < 150)
            #expect(MissingNumber.answers.contains(puzzle.answer))
        }
        #expect(MissingNumber(factor: 6, addend: 3, answer: 7).total == 45)
    }

    /// Typing 7 every time would get through sooner or later.
    @Test(arguments: MissingNumber.answers)
    func theLastWrongNumberIsNeverTheNextAnswer(wrong: Int) {
        var maker = PuzzleMaker(kind: .missingNumber)
        maker.missed(with: wrong)
        for _ in 0 ..< 200 {
            guard case let .missingNumber(puzzle) = maker.next() else { Issue.record("Another kind"); return }
            #expect(puzzle.answer != wrong)
        }
    }

    // MARK: - Remember Numbers

    @Test func theNumbersHaveToBePutInOrder() {
        for _ in Self.many {
            let backwards = RememberNumbers.random(.backwards)
            #expect(Set(backwards.numbers).count == RememberNumbers.count)
            #expect(backwards.answer != backwards.numbers)
            let sorted = RememberNumbers(numbers: backwards.numbers, order: .lowToHigh)
            #expect(sorted.answer != sorted.numbers && sorted.answer != backwards.answer)
        }
        #expect(RememberNumbers(numbers: [3, 1, 7, 2], order: .backwards).answer == [2, 7, 1, 3])
        #expect(RememberNumbers(numbers: [3, 1, 7, 2], order: .lowToHigh).answer == [1, 2, 3, 7])
    }

    @Test func theOrderTakesTurnsButNotAfterAMistake() {
        func order(_ maker: PuzzleMaker) -> RememberNumbers.Order? {
            guard case let .rememberNumbers(puzzle) = maker.next() else { return nil }
            return puzzle.order
        }
        var maker = PuzzleMaker(kind: .rememberNumbers)
        let first = order(maker)
        maker.missed(with: nil)
        #expect(order(maker) == first)
        maker.solved()
        #expect(order(maker) != first)
        maker.solved()
        #expect(order(maker) == first)
    }

    // MARK: - Numbers and Letters

    @Test func theOrderTakesTurnsBetweenNumbersAndLetters() {
        for _ in Self.many {
            let texts = NumbersAndLetters.random().circles.map(\.text)
            #expect(texts.count == 10)
            let numbers = stride(from: 0, to: 10, by: 2).compactMap { Int(texts[$0]) }
            let letters = stride(from: 1, to: 10, by: 2).compactMap { texts[$0].first?.asciiValue }
            #expect(zip(numbers, numbers.dropFirst()).allSatisfy { $1 == $0 + 1 } && numbers.count == 5)
            #expect(zip(letters, letters.dropFirst()).allSatisfy { $1 == $0 + 1 } && letters.count == 5)
            #expect(!Set(["B", "8"]).isSubset(of: texts) && !Set(["G", "6"]).isSubset(of: texts))
        }
    }

    @Test func noTwoCirclesShareAPlace() {
        for _ in Self.many {
            let circles = NumbersAndLetters.random().circles
            #expect(Set(circles.map(\.place)).count == circles.count)
            #expect(circles.allSatisfy { (0 ..< NumbersAndLetters.places).contains($0.place) })
            #expect(circles.allSatisfy { abs($0.nudge.x) <= 1 && abs($0.nudge.y) <= 1 })
        }
    }

    @Test func tappingThemInOrderSolvesIt() {
        var puzzle = NumbersAndLetters.random()
        for index in 0 ..< 9 { #expect(puzzle.tap(index) == .right) }
        #expect(!puzzle.isSolved)
        #expect(puzzle.tap(9) == .last)
        #expect(puzzle.isSolved)
    }

    @Test func aMistakeTakesThreeAway() {
        var puzzle = NumbersAndLetters.random()
        for index in 0 ..< 5 { _ = puzzle.tap(index) }
        #expect(puzzle.tap(8) == .wrong)
        #expect(puzzle.done == 2)
        // A second tap on it is the same mistake, and so is one on a circle that's done.
        #expect(puzzle.tap(8) == .ignored && puzzle.tap(1) == .ignored)
        #expect(puzzle.done == 2)
        #expect(puzzle.tap(7) == .wrong)
        #expect(puzzle.done == 0)
        #expect(puzzle.tap(0) == .right)
    }

    /// Someone who taps circles without looking.
    @Test func tappingThemAllDoesntSolveIt() {
        let solved = (0 ..< 200).count { _ in
            var puzzle = NumbersAndLetters.random()
            for _ in 0 ..< 60 where !puzzle.isSolved { _ = puzzle.tap(.random(in: puzzle.done ..< 10)) }
            return puzzle.isSolved
        }
        #expect(solved < 20)
    }

    // MARK: - Which Side

    @Test func bothKindsAndBothSidesComeUp() {
        for _ in Self.many {
            let steps = WhichSide.random(tapsFilled: .random()).steps
            #expect(steps.count == WhichSide.count)
            #expect((3 ... 5).contains(steps.count { $0.isFilled }))
            #expect(Set(steps.map(\.side)).count == 2)
        }
    }

    @Test func oneKindIsTappedAndTheOtherIsNot() {
        let steps = [WhichSide.Step(side: .left, isFilled: true), .init(side: .left, isFilled: false)]
        var puzzle = WhichSide(steps: steps, tapsFilled: true)
        #expect(puzzle.answer == .left)
        #expect(puzzle.tap(.left) == .right)
        #expect(puzzle.answer == .right)
        #expect(puzzle.tap(.left) == .wrong)
        #expect(puzzle.done == 1)
        #expect(puzzle.tap(.right) == .last)
        #expect(WhichSide(steps: steps, tapsFilled: false).answer == .right)
    }

    /// Two answers are easy to guess. In a row they aren't: one in 256.
    @Test func guessingHardlyEverWorks() {
        let solved = (0 ..< 2000).count { _ in
            var puzzle = WhichSide.random(tapsFilled: .random())
            while true {
                switch puzzle.tap(WhichSide.Side.allCases.randomElement()!) {
                case .right: continue
                case .last: return true
                case .wrong: return false
                }
            }
        }
        #expect(solved < 40)
    }

    @Test(arguments: WhichSide.Side.allCases)
    func oneSideAllTheTimeNeverWorks(side: WhichSide.Side) {
        for _ in Self.many {
            var puzzle = WhichSide.random(tapsFilled: .random())
            var tap = puzzle.tap(side)
            while tap == .right { tap = puzzle.tap(side) }
            #expect(tap == .wrong || puzzle.steps.map { $0.isFilled == puzzle.tapsFilled ? $0.side : $0.side.other } == Array(repeating: side, count: WhichSide.count))
        }
    }

    @Test func theRuleOnlyTurnsAroundOnceItIsSolved() {
        func rule(_ maker: PuzzleMaker) -> Bool? {
            guard case let .whichSide(puzzle) = maker.next() else { return nil }
            return puzzle.tapsFilled
        }
        var maker = PuzzleMaker(kind: .whichSide)
        let first = rule(maker)
        maker.missed(with: nil)
        #expect(first != nil && rule(maker) == first)
        maker.solved()
        #expect(rule(maker) != first)
    }

    // MARK: - Remember Squares

    @Test func theSquaresAreNeverOneShape() {
        for _ in Self.many {
            let squares = RememberSquares.random().squares
            #expect(squares.count == RememberSquares.count)
            #expect(!RememberSquares.hasShape(squares))
        }
    }

    @Test(arguments: [
        [0, 1, 2, 7, 12], [0, 4, 8, 3, 14], [0, 5, 10, 3, 12], [0, 1, 4, 5, 15], [0, 3, 5, 12, 15]
    ] as [Set<Int>])
    func aShapeIsFound(squares: Set<Int>) {
        #expect(RememberSquares.hasShape(squares))
    }

    // MARK: - One Line

    @Test func everyLineCanBeDrawn() {
        for _ in Self.many {
            var puzzle = OneLine.random()
            #expect(puzzle.numbers.first == puzzle.solution.first && puzzle.numbers.last == puzzle.solution.last)
            #expect(Set(puzzle.solution).count == 16 && puzzle.numbers.count == OneLine.numberCount)
            for square in puzzle.solution.dropFirst().dropLast() {
                #expect(puzzle.drag(to: square) == .moved)
                #expect(!puzzle.isStuck)
            }
            #expect(puzzle.drag(to: puzzle.solution[15]) == .last)
            #expect(puzzle.isSolved && !puzzle.isStuck)
        }
    }

    /// Row by row, there and back: 0 to 3, 7 to 4, 8 to 11, 15 to 12.
    private static let snake = OneLine(
        solution: [0, 1, 2, 3, 7, 6, 5, 4, 8, 9, 10, 11, 15, 14, 13, 12], numbers: [0, 2, 5, 11, 12]
    )

    @Test func theLineGoesStraightAndStopsAtWhatIsInTheWay() {
        var puzzle = Self.snake
        #expect(puzzle.drag(to: 3) == .moved)
        #expect(puzzle.line == [0, 1, 2, 3])
        // Around a corner takes two.
        #expect(puzzle.drag(to: 6) == .ignored)
        #expect(puzzle.drag(to: 7) == .moved && puzzle.drag(to: 4) == .moved)
        #expect(puzzle.line == [0, 1, 2, 3, 7, 6, 5, 4])
        // Over its own line it doesn't go.
        #expect(puzzle.drag(to: 1) == .ignored && puzzle.drag(to: 99) == .ignored && puzzle.drag(to: -1) == .ignored)
        #expect(puzzle.emptyCount == 8)
    }

    @Test func goingBackTakesTheLineBack() {
        var puzzle = Self.snake
        _ = puzzle.drag(to: 2)
        #expect(puzzle.drag(to: 1) == .moved)
        #expect(puzzle.line == [0, 1])
    }

    @Test func theNumbersComeInOrder() {
        var puzzle = Self.snake
        #expect(puzzle.drag(to: 12) == .tooSoon(first: 2, then: 5))
        // It went as far as it could.
        #expect(puzzle.line == [0, 4, 8])
    }

    @Test func resettingStartsOver() {
        var puzzle = Self.snake
        #expect(!puzzle.isStarted)
        _ = puzzle.drag(to: 3)
        _ = puzzle.drag(to: 7)
        #expect(puzzle.isStarted)
        puzzle.reset()
        #expect(puzzle == Self.snake)
    }

    @Test func aDeadEndIsNoticed() {
        var puzzle = Self.snake
        for square in [1, 5] { _ = puzzle.drag(to: square) }
        #expect(!puzzle.isStuck)
        puzzle = OneLine(solution: Self.snake.solution, numbers: [5, 1, 0, 4, 12])
        for square in [1, 0, 4] { _ = puzzle.drag(to: square) }
        #expect(!puzzle.isStuck)
        // The last number, with squares still empty.
        for square in [8, 12] { _ = puzzle.drag(to: square) }
        #expect(puzzle.isStuck && puzzle.emptyCount == 10)
    }

    @Test func noMoreSquaresCanBePickedThanThereWere() {
        var puzzle = RememberSquares(squares: [0, 3, 5, 10, 14])
        for square in [0, 3, 5, 10, 15, 14] { puzzle.pick(square) }
        #expect(puzzle.picked == [0, 3, 5, 10, 15] && puzzle.isFull && !puzzle.isRight)
        // Taking one back makes room for another.
        puzzle.pick(15)
        #expect(!puzzle.isFull)
        puzzle.pick(14)
        #expect(puzzle.isRight)
    }

    /// Long enough to see that it's gone, and never the same twice in a row for long.
    @Test func theGapBetweenCirclesCantBeTappedToABeat() {
        let gaps = (0 ..< 200).map { _ in WhichSide.gap() }
        #expect(gaps.allSatisfy { $0 >= .milliseconds(260) && $0 <= .milliseconds(520) })
        #expect(Set(gaps).count > 20)
    }

    // MARK: - Moving Dots

    private func gap(_ puzzle: MovingDots) -> Double {
        var least = Double.infinity
        for (index, dot) in puzzle.dots.enumerated() {
            for other in puzzle.dots[(index + 1)...] {
                let between = dot.position - other.position
                least = min(least, (between * between).sum().squareRoot())
            }
        }
        return least
    }

    @Test(arguments: [[353, 430], [400, 296]] as [SIMD2<Double>])
    func theDotsStayApartAndInside(area: SIMD2<Double>) {
        for _ in 0 ..< 40 {
            var puzzle = MovingDots.random(area: area)
            let start = puzzle.dots
            puzzle.move(for: 1 / 60)
            #expect(puzzle.dots == start && puzzle.phase == .showing)
            puzzle.start()
            #expect(puzzle.phase == .moving)
            var frames = 0
            while !puzzle.isOver {
                puzzle.move(for: 1 / 60)
                frames += 1
                #expect(gap(puzzle) > 2 * MovingDots.radius + 12)
                #expect(puzzle.dots.allSatisfy { dot in
                    dot.position.x >= MovingDots.radius && dot.position.x <= area.x - MovingDots.radius
                        && dot.position.y >= MovingDots.radius && dot.position.y <= area.y - MovingDots.radius
                })
            }
            #expect((270 ... 280).contains(frames))
            #expect(puzzle.dots != start && puzzle.red.count == MovingDots.redCount)
            let end = puzzle.dots
            puzzle.move(for: 1)
            #expect(puzzle.dots == end)
        }
    }

    /// After a hiccup they'd be somewhere else, and nobody could have followed them.
    @Test func theDotsNeverJump() {
        var puzzle = MovingDots.random()
        puzzle.start()
        for _ in 0 ..< 60 { puzzle.move(for: 1 / 60) }
        let before = puzzle.dots
        puzzle.move(for: 3)
        for (dot, last) in zip(puzzle.dots, before) {
            let moved = dot.position - last.position
            #expect((moved * moved).sum().squareRoot() < 20)
        }
        #expect(puzzle.time < 1.1)
    }

    @Test func theDotsCanOnlyBePickedOnceTheyStop() {
        var puzzle = MovingDots.random()
        puzzle.pick(0)
        puzzle.start()
        puzzle.pick(0)
        #expect(puzzle.picked.isEmpty)
        while !puzzle.isOver { puzzle.move(for: 1 / 60) }
        #expect(puzzle.phase == .picking)
        for dot in 0 ..< 4 { puzzle.pick(dot) }
        // No more than there were red ones.
        #expect(puzzle.picked == [0, 1, 2] && puzzle.isFull)
        puzzle.pick(1)
        #expect(puzzle.picked == [0, 2] && !puzzle.isFull)
        for dot in puzzle.picked { puzzle.pick(dot) }
        for dot in puzzle.red { puzzle.pick(dot) }
        #expect(puzzle.isRight)
    }

    @Test func turningTheScreenKeepsThemInside() {
        for _ in 0 ..< 100 {
            var puzzle = MovingDots.random()
            puzzle.fit([400, 296])
            #expect(puzzle.dots.allSatisfy { $0.position.y <= 296 - MovingDots.radius })
            #expect(gap(puzzle) > 2 * MovingDots.radius)
            #expect(puzzle.area == [400, 296])
        }
    }

    // MARK: - What's right

    @Test func onlyTheAnswerIsRight() {
        let gap = MissingNumber(factor: 6, addend: 3, answer: 7)
        #expect(gap.isRight(7) && !gap.isRight(8) && !gap.isRight(45))

        let backwards = RememberNumbers(numbers: [3, 1, 7, 2], order: .backwards)
        #expect(backwards.isRight([2, 7, 1, 3]))
        #expect(!backwards.isRight([3, 1, 7, 2]) && !backwards.isRight([1, 2, 3, 7]) && !backwards.isRight([2, 7, 1]))
        let lowToHigh = RememberNumbers(numbers: [3, 1, 7, 2], order: .lowToHigh)
        #expect(lowToHigh.isRight([1, 2, 3, 7]) && !lowToHigh.isRight([2, 7, 1, 3]))

        let squares = RememberSquares.random()
        #expect(squares.isRight(squares.squares))
        #expect(!squares.isRight(Set(squares.squares.dropFirst())) && !squares.isRight(Set(0 ..< 16)))

        let dots = MovingDots.random()
        #expect(dots.isRight(dots.red))
        #expect(!dots.isRight(Set(dots.red.dropFirst())) && !dots.isRight(Set(dots.dots.indices)))
    }

    // MARK: - All of them

    @Test(arguments: PuzzleKind.allCases)
    func theMakerMakesTheKindItIsFor(kind: PuzzleKind) {
        let made: PuzzleKind = switch PuzzleMaker(kind: kind).next() {
        case .missingNumber: .missingNumber
        case .movingDots: .movingDots
        case .rememberNumbers: .rememberNumbers
        case .numbersAndLetters: .numbersAndLetters
        case .oneLine: .oneLine
        case .whichSide: .whichSide
        case .rememberSquares: .rememberSquares
        }
        #expect(made == kind)
    }

    /// They're in people's databases.
    @Test func theSavedNamesStayTheSame() {
        #expect(PuzzleKind.allCases.map(\.rawValue) == [
            "missingNumber", "movingDots", "rememberNumbers", "numbersAndLetters", "oneLine", "whichSide", "rememberSquares"
        ])
    }
}
