import Foundation

/// One line through every square, past the numbers in order.
struct OneLine: Hashable, Sendable {
    enum Step: Hashable, Sendable {
        case moved
        case last
        /// That number has to wait for this one.
        case tooSoon(first: Int, then: Int)
        case ignored
    }

    static let side = 4
    static let numberCount = 5
    private static let squares = side * side

    /// The squares with a number, from 1 up. The line starts on the first and ends on the last.
    let numbers: [Int]
    /// One way to do it. There can be more.
    let solution: [Int]
    /// The squares the line goes through so far.
    private(set) var line: [Int]

    init(solution: [Int], numbers: [Int]) {
        self.solution = solution
        self.numbers = numbers
        line = [numbers[0]]
    }

    var end: Int {
        line[line.count - 1]
    }

    var emptyCount: Int {
        Self.squares - line.count
    }

    var isSolved: Bool {
        emptyCount == 0
    }

    /// There are squares left, but none the line can go to.
    var isStuck: Bool {
        !isSolved && (end == numbers.last || !Self.neighbors(of: end).contains(where: canGo))
    }

    var canUndo: Bool {
        line.count > 1
    }

    /// Goes straight there, and stops at whatever is in the way. Going back along the
    /// line takes it back.
    mutating func drag(to square: Int) -> Step {
        guard (0 ..< Self.squares).contains(square), !isSolved else { return .ignored }
        // Crossing the line isn't going back.
        guard !line.contains(square) || square == line.dropLast().last else { return .ignored }
        var result = Step.ignored
        while end != square {
            let (row, column) = (end / Self.side, end % Self.side)
            let (toRow, toColumn) = (square / Self.side, square % Self.side)
            guard row == toRow || column == toColumn else { return result }
            let next = row == toRow ? end + (toColumn - column).signum() : end + (toRow - row).signum() * Self.side
            let step = go(to: next)
            guard step == .moved else { return step == .ignored ? result : step }
            result = step
        }
        return result
    }

    private mutating func go(to square: Int) -> Step {
        if square == line.dropLast().last {
            line.removeLast()
            return .moved
        }
        guard !line.contains(square) else { return .ignored }
        if let index = numbers.firstIndex(of: square), index != reached {
            return .tooSoon(first: reached + 1, then: index + 1)
        }
        line.append(square)
        return isSolved ? .last : .moved
    }

    /// Back to the last number.
    mutating func undo() {
        guard canUndo else { return }
        let last = line.dropLast().lastIndex(where: numbers.contains) ?? 0
        line = Array(line[...last])
    }

    /// How many of the numbers the line has been to.
    private var reached: Int {
        numbers.count(where: line.contains)
    }

    private func canGo(to square: Int) -> Bool {
        !line.contains(square) && numbers.firstIndex(of: square).map { $0 == reached } ?? true
    }

    private static func neighbors(of square: Int) -> [Int] {
        let (row, column) = (square / side, square % side)
        return [(row - 1, column), (row + 1, column), (row, column - 1), (row, column + 1)]
            .filter { (0 ..< side).contains($0.0) && (0 ..< side).contains($0.1) }
            .map { $0.0 * side + $0.1 }
    }

    // MARK: - Making one

    static func random() -> OneLine {
        while true {
            guard let path = fullPath() else { continue }
            // The middle ones are never next to each other along the line, or it's obvious.
            let middle = (2 ... squares - 3).shuffled().prefix(numberCount - 2).sorted()
            guard zip(middle, middle.dropFirst()).allSatisfy({ $1 - $0 >= 2 }) else { continue }
            return OneLine(solution: path, numbers: ([0] + middle + [squares - 1]).map { path[$0] })
        }
    }

    /// Always takes the square with the fewest ways out, which nearly always works.
    private static func fullPath() -> [Int]? {
        var path = [Int.random(in: 0 ..< squares)]
        func free(_ square: Int) -> [Int] {
            neighbors(of: square).filter { !path.contains($0) }
        }
        while path.count < squares {
            guard let next = free(path[path.count - 1]).shuffled().min(by: { free($0).count < free($1).count }) else { return nil }
            path.append(next)
        }
        return path
    }
}
