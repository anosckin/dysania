import Foundation

/// Circles to tap in turns: 5, K, 6, L and so on. They are somewhere else every time.
struct NumbersAndLetters: Hashable, Sendable {
    struct Circle: Hashable, Sendable {
        let text: String
        /// One of the twelve places there are, counted along the rows.
        let place: Int
        /// How far it is from the middle of its place, from -1 to 1. Keeps them from
        /// looking like a grid.
        let nudge: SIMD2<Double>
    }

    enum Tap: Hashable, Sendable {
        case right
        case last
        case wrong
        /// Already done, or the same wrong one twice.
        case ignored
    }

    static let places = 12
    /// How many circles a mistake takes away. With fewer, tapping them all until one
    /// works is quicker than looking.
    static let setback = 3
    private static let pairs = 5
    /// Without the ones that look like a number.
    private static let letters = Array("ABCDEFGHJKLMNPRTUVWXY")

    /// In the order they have to be tapped.
    let circles: [Circle]
    private(set) var done = 0
    private var lastWrong: Int?

    init(circles: [Circle]) {
        self.circles = circles
    }

    var isSolved: Bool {
        done == circles.count
    }

    mutating func tap(_ index: Int) -> Tap {
        guard index >= done, index != lastWrong else { return .ignored }
        guard index == done else {
            lastWrong = index
            done = max(0, done - Self.setback)
            return .wrong
        }
        lastWrong = nil
        done += 1
        return isSolved ? .last : .right
    }

    static func random() -> NumbersAndLetters {
        while true {
            let first = Int.random(in: 1 ... 9)
            let start = Int.random(in: 0 ... letters.count - pairs)
            let run = letters[start ..< start + pairs]
            // Nobody should have to work out which letters are left out.
            guard run.last!.asciiValue! - run.first!.asciiValue! == UInt8(pairs - 1) else { continue }
            let texts = zip(first..., run).flatMap { ["\($0)", String($1)] }
            // Without glasses a B looks like an 8 and a G like a 6.
            guard ![["B", "8"], ["G", "6"]].contains(where: { Set($0).isSubset(of: texts) }) else { continue }
            let places = (0 ..< places).shuffled()
            return NumbersAndLetters(circles: zip(texts, places).map { text, place in
                Circle(text: text, place: place, nudge: [.random(in: -1 ... 1), .random(in: -1 ... 1)])
            })
        }
    }
}
