import CoreData
import Foundation

extension SiriTip: PersistableSingleton {
    static let entityName = "CDSiriTip"
    static let defaultValue = SiriTip(closedAt: nil, wasUsed: false)

    static func map(_ cd: CDSiriTip) -> SiriTip {
        SiriTip(closedAt: cd.closedAt, wasUsed: cd.wasUsed)
    }

    static func apply(_ value: SiriTip, to cd: CDSiriTip) {
        cd.id = singletonId
        cd.closedAt = value.closedAt
        cd.wasUsed = value.wasUsed
    }
}
