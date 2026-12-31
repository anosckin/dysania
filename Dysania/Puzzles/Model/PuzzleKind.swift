import Foundation

/// A kind of puzzle that can end an alarm. The raw values are what's saved, and the
/// order is the one they're offered in.
enum PuzzleKind: String, CaseIterable, Identifiable, Sendable {
    enum Difficulty: Sendable {
        case easy
        case medium
        case hard

        var name: String {
            switch self {
            case .easy: "Easy"
            case .medium: "Medium"
            case .hard: "Hard"
            }
        }
    }

    case missingNumber
    case movingDots
    case rememberNumbers
    case numbersAndLetters
    case oneLine
    case whichSide
    case rememberSquares

    var id: Self {
        self
    }

    var name: String {
        switch self {
        case .missingNumber: "Missing Number"
        case .movingDots: "Moving Dots"
        case .rememberNumbers: "Remember Numbers"
        case .numbersAndLetters: "Numbers and Letters"
        case .oneLine: "One Line"
        case .whichSide: "Which Side"
        case .rememberSquares: "Remember Squares"
        }
    }

    /// How much there is to work out. How long it takes counts too.
    var difficulty: Difficulty {
        switch self {
        case .movingDots, .numbersAndLetters, .rememberSquares: .easy
        case .missingNumber, .rememberNumbers, .whichSide: .medium
        case .oneLine: .hard
        }
    }

    /// Can be solved without seeing it. Following dots and drawing a line can't.
    var worksWithVoiceOver: Bool {
        switch self {
        case .missingNumber, .rememberNumbers, .numbersAndLetters, .whichSide, .rememberSquares: true
        case .movingDots, .oneLine: false
        }
    }

    var about: String {
        switch self {
        case .missingNumber: "Work out what goes in the gap"
        case .movingDots: "Follow three moving dots"
        case .rememberNumbers: "Type four numbers from memory"
        case .numbersAndLetters: "5, K, 6, L, 7 and so on"
        case .oneLine: "Draw through every square"
        case .whichSide: "Tap the circle, or the other side"
        case .rememberSquares: "Tap the same five squares"
        }
    }
}
