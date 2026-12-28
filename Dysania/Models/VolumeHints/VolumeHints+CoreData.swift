import CoreData
import Foundation

extension VolumeHints: PersistableSingleton {
    static let entityName = "CDVolumeHints"
    static let defaultValue = VolumeHints(tip: .waiting, question: .waiting)

    static func map(_ cd: CDVolumeHints) -> VolumeHints {
        VolumeHints(
            tip: Progress(rawValue: cd.tip) ?? defaultValue.tip,
            question: Progress(rawValue: cd.question) ?? defaultValue.question
        )
    }

    static func apply(_ value: VolumeHints, to cd: CDVolumeHints) {
        cd.id = singletonId
        cd.tip = value.tip.rawValue
        cd.question = value.question.rawValue
    }
}
