import CoreData
import Foundation

@objc(CDPuzzleSettings)
final class CDPuzzleSettings: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var isOn: Bool
    @NSManaged var kinds: [String]
    @NSManaged var amount: Int32
    /// `nil` in a database from before a puzzle could have its own.
    @NSManaged var ownAmounts: [String: Int]?
    @NSManaged var lastKind: String?
    @NSManaged var startedAt: Date?
    @NSManaged var solved: Int32
}
