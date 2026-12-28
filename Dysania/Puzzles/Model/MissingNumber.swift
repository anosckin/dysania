import Foundation

/// "6 × _ + 3 = 45"
struct MissingNumber: Hashable, Sendable {
    static let answers = 3 ... 12

    let factor: Int
    let addend: Int
    let answer: Int

    var total: Int {
        factor * answer + addend
    }

    func isRight(_ number: Int) -> Bool {
        number == answer
    }

    /// Small numbers: enough to need a clear head, but not paper. With a number to leave
    /// out, typing the same one every time never gets anywhere.
    static func random(not wrong: Int? = nil) -> MissingNumber {
        MissingNumber(
            factor: .random(in: 3 ... 9),
            addend: .random(in: 5 ... 20),
            answer: answers.filter { $0 != wrong }.randomElement() ?? answers.lowerBound
        )
    }
}
