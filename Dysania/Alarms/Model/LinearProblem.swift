import Foundation

/// "y = 3x + 7, and y is 22. What's x?"
struct LinearProblem: Hashable, Sendable {
    let slope: Int
    let intercept: Int
    let x: Int

    var y: Int {
        slope * x + intercept
    }

    /// Small whole numbers: enough to need a clear head, but not paper.
    static func random() -> LinearProblem {
        LinearProblem(slope: .random(in: 2 ... 9), intercept: .random(in: 1 ... 20), x: .random(in: 2 ... 12))
    }
}
