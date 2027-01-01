import Foundation

/// One puzzle to solve.
enum Puzzle: Hashable, Sendable {
    case missingNumber(MissingNumber)
    case movingDots(MovingDots)
    case rememberNumbers(RememberNumbers)
    case numbersAndLetters(NumbersAndLetters)
    case oneLine(OneLine)
    case whichSide(WhichSide)
    case rememberSquares(RememberSquares)

    /// There's nothing to see of it at first.
    var startsHidden: Bool {
        if case .whichSide = self { return true }
        return false
    }
}

/// Makes one puzzle after another. It remembers just enough of the last one that doing
/// the same thing again and again never works.
struct PuzzleMaker: Sendable {
    let kind: PuzzleKind
    /// The next answer is never this one.
    private var wrongNumber: Int?
    /// Asked for in turn, and again after a mistake.
    private var order: RememberNumbers.Order = Bool.random() ? .backwards : .lowToHigh
    /// Also in turn. Starting over with the rule the other way around would be a trap.
    private var tapsFilled = Bool.random()

    init(kind: PuzzleKind) {
        self.kind = kind
    }

    func next() -> Puzzle {
        switch kind {
        case .missingNumber: .missingNumber(.random(not: wrongNumber))
        case .movingDots: .movingDots(.random())
        case .rememberNumbers: .rememberNumbers(.random(order))
        case .numbersAndLetters: .numbersAndLetters(.random())
        case .oneLine: .oneLine(.random())
        case .whichSide: .whichSide(.random(tapsFilled: tapsFilled))
        case .rememberSquares: .rememberSquares(.random())
        }
    }

    mutating func solved() {
        wrongNumber = nil
        order = order == .backwards ? .lowToHigh : .backwards
        tapsFilled.toggle()
    }

    mutating func missed(with number: Int?) {
        wrongNumber = number
    }
}
