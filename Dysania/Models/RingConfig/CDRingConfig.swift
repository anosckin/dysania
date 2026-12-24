import CoreData
import Foundation

@objc(CDRingConfig)
final class CDRingConfig: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var name: String
    @NSManaged var rings: [Int]
}
