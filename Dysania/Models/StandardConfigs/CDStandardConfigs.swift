import CoreData
import Foundation

@objc(CDStandardConfigs)
final class CDStandardConfigs: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var removed: [String]
    // What new alarms start with. Not named "new…": Objective-C takes that for a
    // method that makes an object, and releases the value once too often.
    @NSManaged var startingSeverity: String?
    @NSManaged var startingConfigId: UUID?
}
