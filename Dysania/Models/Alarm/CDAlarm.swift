import CoreData
import Foundation

@objc(CDAlarm)
final class CDAlarm: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var name: String
    @NSManaged var upByMinutes: Int32
    /// One bit per weekday.
    @NSManaged var weekdays: Int32
    @NSManaged var rings: [Int]
    @NSManaged var severity: String?
    @NSManaged var configId: UUID?
    @NSManaged var turnedOnAt: Date?
    @NSManaged var quietUntil: Date?
}
