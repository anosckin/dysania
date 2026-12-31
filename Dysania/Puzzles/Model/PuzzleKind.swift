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
            case .easy: String(localized: "Easy")
            case .medium: String(localized: "Medium")
            case .hard: String(localized: "Hard")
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
        case .missingNumber: String(localized: "Missing Number")
        case .movingDots: String(localized: "Moving Dots")
        case .rememberNumbers: String(localized: "Remember Numbers")
        case .numbersAndLetters: String(localized: "Numbers and Letters")
        case .oneLine: String(localized: "One Line")
        case .whichSide: String(localized: "Which Side")
        case .rememberSquares: String(localized: "Remember Squares")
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
        case .missingNumber: String(localized: "Work out what goes in the gap")
        case .movingDots: String(localized: "Follow three moving dots")
        case .rememberNumbers: String(localized: "Type four numbers from memory")
        case .numbersAndLetters: String(localized: "5, K, 6, L, 7 and so on")
        case .oneLine: String(localized: "Draw through every square")
        case .whichSide: String(localized: "Tap the circle, or the other side")
        case .rememberSquares: String(localized: "Tap the same five squares")
        }
    }
}
