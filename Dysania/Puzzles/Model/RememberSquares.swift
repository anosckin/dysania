import Foundation

/// Five squares to remember and find again.
struct RememberSquares: Hashable, Sendable {
    static let side = 4
    static let count = 5

    /// How long there's nothing to see before they can be picked.
    static let hiddenFor = Duration.seconds(1)

    /// Counted along the rows.
    let squares: Set<Int>
    private(set) var picked: Set<Int> = []

    init(squares: Set<Int>) {
        self.squares = squares
    }

    var isFull: Bool {
        picked.count == Self.count
    }

    var isRight: Bool {
        isRight(picked)
    }

    func isRight(_ picked: Set<Int>) -> Bool {
        picked == squares
    }

    mutating func pick(_ square: Int) {
        picked.toggle(square, limit: Self.count)
    }

    /// Nothing that can be remembered as one shape: no three in a line, no block of four,
    /// and not the same on both halves.
    static func random() -> RememberSquares {
        while true {
            let squares = Set((0 ..< side * side).shuffled().prefix(count))
            guard !hasShape(squares) else { continue }
            return RememberSquares(squares: squares)
        }
    }

    static func hasShape(_ squares: Set<Int>) -> Bool {
        func has(_ row: Int, _ column: Int) -> Bool {
            (0 ..< side).contains(row) && (0 ..< side).contains(column) && squares.contains(row * side + column)
        }
        func isSame(when move: (_ row: Int, _ column: Int) -> (Int, Int)) -> Bool {
            squares.allSatisfy { square in
                let (row, column) = move(square / side, square % side)
                return has(row, column)
            }
        }

        let hasPart = squares.contains { square in
            let (row, column) = (square / side, square % side)
            let isLine = [(0, 1), (1, 0), (1, 1), (1, -1)].contains { down, right in
                has(row + down, column + right) && has(row + 2 * down, column + 2 * right)
            }
            return isLine || (has(row + 1, column) && has(row, column + 1) && has(row + 1, column + 1))
        }
        return hasPart
            || isSame { ($0, side - 1 - $1) }
            || isSame { (side - 1 - $0, $1) }
            || isSame { ($1, $0) }
    }
}
