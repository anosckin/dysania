import CoreData
import Foundation

/// For things there is only one of. The row has a fixed id, so there's never a
/// question of which row is the right one.
protocol PersistableSingleton: Sendable {
    associatedtype CDEntity: NSManagedObject
    static var entityName: String { get }
    static var defaultValue: Self { get }
    static func map(_ cd: CDEntity) -> Self
    static func apply(_ value: Self, to cd: CDEntity)
}

extension PersistableSingleton {
    /// The same for all of them, because each has a table of its own.
    static var singletonId: UUID {
        UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    }
}
