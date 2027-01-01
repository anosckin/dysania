import CoreData
import Foundation

extension PuzzleSettings: PersistableSingleton {
    static let entityName = "CDPuzzleSettings"
    static let defaultValue = PuzzleSettings(
        isOn: true,
        kinds: [.missingNumber, .movingDots, .rememberNumbers],
        amount: 2,
        ownAmounts: [:],
        lastKind: nil,
        startedAt: nil,
        solved: 0
    )

    static func map(_ cd: CDPuzzleSettings) -> PuzzleSettings {
        let kinds = cd.kinds.compactMap(PuzzleKind.init)
        return PuzzleSettings(
            isOn: cd.isOn,
            kinds: kinds.isEmpty ? defaultValue.kinds : kinds,
            amount: allowed(Int(cd.amount)),
            ownAmounts: (cd.ownAmounts ?? [:]).reduce(into: [:]) { result, own in
                guard let kind = PuzzleKind(rawValue: own.key) else { return }
                result[kind] = allowed(own.value)
            },
            lastKind: cd.lastKind.flatMap(PuzzleKind.init),
            startedAt: cd.startedAt,
            solved: Int(cd.solved)
        )
    }

    static func apply(_ value: PuzzleSettings, to cd: CDPuzzleSettings) {
        cd.id = singletonId
        cd.isOn = value.isOn
        cd.kinds = value.kinds.map(\.rawValue)
        cd.amount = Int32(value.amount)
        cd.ownAmounts = value.ownAmounts.reduce(into: [:]) { $0[$1.key.rawValue] = $1.value }
        cd.lastKind = value.lastKind?.rawValue
        cd.startedAt = value.startedAt
        cd.solved = Int32(value.solved)
    }

    private static func allowed(_ amount: Int) -> Int {
        min(max(amount, amounts.lowerBound), amounts.upperBound)
    }
}
