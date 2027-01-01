import CoreData
import Foundation

@objc(CDSiriTip)
final class CDSiriTip: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var closedAt: Date?
    @NSManaged var wasUsed: Bool
}
