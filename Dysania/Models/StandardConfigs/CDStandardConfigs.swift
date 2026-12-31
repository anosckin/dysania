import CoreData
import Foundation

@objc(CDStandardConfigs)
final class CDStandardConfigs: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var removed: [String]
}
