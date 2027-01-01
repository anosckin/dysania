import Foundation

/// Four numbers to remember, then type in another order.
struct RememberNumbers: Hashable, Sendable {
    enum Order: Sendable {
        case backwards
        case lowToHigh
    }

    static let count = 4
    /// How long there's nothing to see before they can be typed.
    static let hiddenFor = Duration.milliseconds(900)

    let numbers: [Int]
    let order: Order

    var answer: [Int] {
        switch order {
        case .backwards: numbers.reversed()
        case .lowToHigh: numbers.sorted()
        }
    }

    func isRight(_ typed: [Int]) -> Bool {
        typed == answer
    }

    /// Never ones where both orders are the same, or that are in order already.
    static func random(_ order: Order) -> RememberNumbers {
        while true {
            let numbers = Array((1 ... 9).shuffled().prefix(count))
            let sorted = numbers.sorted()
            guard numbers != sorted, numbers.reversed() != sorted else { continue }
            return RememberNumbers(numbers: numbers, order: order)
        }
    }
}
