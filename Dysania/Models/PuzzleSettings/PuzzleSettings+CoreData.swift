import CoreData
import Foundation

extension PuzzleSettings: PersistableSingleton {
    static let entityName = "CDPuzzleSettings"
    static let defaultValue = PuzzleSettings(
        kinds: [.missingNumber, .movingDots, .rememberNumbers],
        amount: 2,
        lastKind: nil,
        startedAt: nil,
        solved: 0
    )

    static func map(_ cd: CDPuzzleSettings) -> PuzzleSettings {
        let kinds = cd.kinds.compactMap(PuzzleKind.init)
        return PuzzleSettings(
            kinds: kinds.isEmpty ? defaultValue.kinds : kinds,
            amount: min(max(Int(cd.amount), amounts.lowerBound), amounts.upperBound),
            lastKind: cd.lastKind.flatMap(PuzzleKind.init),
            startedAt: cd.startedAt,
            solved: Int(cd.solved)
        )
    }

    static func apply(_ value: PuzzleSettings, to cd: CDPuzzleSettings) {
        cd.id = singletonId
        cd.kinds = value.kinds.map(\.rawValue)
        cd.amount = Int32(value.amount)
        cd.lastKind = value.lastKind?.rawValue
        cd.startedAt = value.startedAt
        cd.solved = Int32(value.solved)
    }
}
