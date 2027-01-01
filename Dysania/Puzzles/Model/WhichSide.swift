import Foundation

/// A circle on one side. One kind has to be tapped, and for the other kind the other side.
///
/// There are only two answers, so trying again until it works would be easy. That's why
/// it takes a number of them in a row.
struct WhichSide: Hashable, Sendable {
    enum Side: CaseIterable, Sendable {
        case left
        case right

        var other: Side {
            self == .left ? .right : .left
        }
    }

    struct Step: Hashable, Sendable {
        let side: Side
        let isFilled: Bool
    }

    enum Tap: Sendable {
        case right
        case last
        case wrong
    }

    static let count = 8

    /// How long there's nothing to see before each circle. Not always as long, so it
    /// can't be tapped to a beat.
    static func gap() -> Duration {
        .milliseconds(.random(in: 260 ... 520))
    }

    let steps: [Step]
    /// Which kind has to be tapped.
    let tapsFilled: Bool
    private(set) var done = 0

    init(steps: [Step], tapsFilled: Bool) {
        self.steps = steps
        self.tapsFilled = tapsFilled
    }

    /// The last one stays there once it's done.
    var step: Step {
        steps[min(done, steps.count - 1)]
    }

    var answer: Side {
        step.isFilled == tapsFilled ? step.side : step.side.other
    }

    mutating func tap(_ side: Side) -> Tap {
        guard side == answer else { return .wrong }
        done += 1
        return done == steps.count ? .last : .right
    }

    /// Both kinds come up often enough, and never the same side four times running.
    static func random(tapsFilled: Bool) -> WhichSide {
        while true {
            let steps = (0 ..< count).map { _ in Step(side: Side.allCases.randomElement()!, isFilled: .random()) }
            let filled = steps.count { $0.isFilled }
            let runs = steps.indices.dropFirst(3).contains { end in Set(steps[end - 3 ... end].map(\.side)).count == 1 }
            guard (3 ... 5).contains(filled), !runs else { continue }
            return WhichSide(steps: steps, tapsFilled: tapsFilled)
        }
    }
}
