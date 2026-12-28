import CoreData
import Foundation

@objc(CDPuzzleSettings)
final class CDPuzzleSettings: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var kinds: [String]
    @NSManaged var amount: Int32
    @NSManaged var lastKind: String?
    @NSManaged var startedAt: Date?
    @NSManaged var solved: Int32
}
