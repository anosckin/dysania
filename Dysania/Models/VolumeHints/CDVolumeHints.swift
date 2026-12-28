import CoreData
import Foundation

@objc(CDVolumeHints)
final class CDVolumeHints: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var tip: String
    @NSManaged var question: String
}
