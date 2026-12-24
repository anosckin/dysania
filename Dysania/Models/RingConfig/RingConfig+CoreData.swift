import CoreData
import Foundation

extension RingConfig: PersistableModel {
    static let entityName = "CDRingConfig"

    static func attributeName(for field: Field) -> String {
        switch field {
        case .name: #keyPath(CDRingConfig.name)
        }
    }

    static func map(_ cd: CDRingConfig) -> RingConfig {
        RingConfig(id: cd.id, name: cd.name, rings: cd.rings)
    }

    static func apply(_ config: RingConfig, to cd: CDRingConfig) {
        cd.id = config.id
        cd.name = config.name
        cd.rings = config.rings
    }
}
