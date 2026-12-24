import CoreData
import Foundation

/// Core Data mapping for a model. Conform in a `Model+CoreData.swift` file so
/// the model itself stays free of storage, the same way `Query` does.
protocol PersistableModel: Queryable {
    associatedtype CDEntity: NSManagedObject
    static var entityName: String { get }
    static func attributeName(for field: Field) -> String
    static func map(_ cd: CDEntity) -> Self
    static func apply(_ value: Self, to cd: CDEntity)
    var id: UUID { get }
}
