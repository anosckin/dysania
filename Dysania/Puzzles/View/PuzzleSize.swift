import SwiftUI

/// How large the puzzles are drawn, so the same ones fit every screen. They're made for
/// an iPhone held upright and grow or shrink from there.
struct PuzzleSize: Equatable {
    var scale: CGFloat = 1
    /// What to do is then on the left and the puzzle on the right.
    var isSideways = false
    /// There's room to spare, so the puzzle isn't pushed down to the thumb.
    var isCentered = false

    init() {}

    init(fitting size: CGSize) {
        isSideways = size.width > size.height && size.height < 560
        isCentered = !isSideways && size.width > 600
        scale = isSideways
            ? min(size.height / 310, size.width / 700, 1.4)
            : min(size.width / 353, size.height / 660, 1.4)
    }

    var width: CGFloat {
        353 * scale
    }

    /// For puzzles that use all the room there is, before it's scaled.
    var room: SIMD2<Double> {
        isSideways ? [400, 296] : [353, 430]
    }

    var area: CGSize {
        CGSize(width: room.x * scale, height: room.y * scale)
    }

    /// For puzzles that are a square.
    var square: CGFloat {
        (isSideways ? 296 : 350) * scale
    }
}

extension EnvironmentValues {
    @Entry var puzzleSize = PuzzleSize()
}
