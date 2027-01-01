import CoreData
import Foundation

extension StandardConfigs: PersistableSingleton {
    static let entityName = "CDStandardConfigs"
    static let defaultValue = StandardConfigs(removed: [])

    static func map(_ cd: CDStandardConfigs) -> StandardConfigs {
        // One that can't be removed is never read as removed, whatever was saved.
        StandardConfigs(
            removed: Set(cd.removed.compactMap(Severity.init)).filter(\.canBeRemoved),
            pickedForNewAlarms: cd.startingConfigId.map(RingPlan.config)
                ?? .severity(cd.startingSeverity.flatMap(Severity.init) ?? .standard)
        )
    }

    static func apply(_ value: StandardConfigs, to cd: CDStandardConfigs) {
        cd.id = singletonId
        cd.removed = value.removed.map(\.rawValue).sorted()
        switch value.pickedForNewAlarms {
        case let .severity(severity):
            cd.startingSeverity = severity.rawValue
            cd.startingConfigId = nil
        case let .config(id):
            cd.startingSeverity = nil
            cd.startingConfigId = id
        case .custom:
            // Custom rings belong to one alarm, so there's nothing to start from.
            cd.startingSeverity = nil
            cd.startingConfigId = nil
        }
    }
}
