import CoreData
import Foundation

extension StandardConfigs: PersistableSingleton {
    static let entityName = "CDStandardConfigs"
    static let defaultValue = StandardConfigs(removed: [])

    static func map(_ cd: CDStandardConfigs) -> StandardConfigs {
        // One that can't be removed is never read as removed, whatever was saved.
        StandardConfigs(removed: Set(cd.removed.compactMap(Severity.init)).filter(\.canBeRemoved))
    }

    static func apply(_ value: StandardConfigs, to cd: CDStandardConfigs) {
        cd.id = singletonId
        cd.removed = value.removed.map(\.rawValue).sorted()
    }
}
