import Foundation

/// A model that can be filtered and sorted. It lists the fields that are allowed,
/// so a typo is a compile error instead of a crash when the query runs.
protocol Queryable: Sendable {
    associatedtype Field: Sendable
}

/// Storage-agnostic query. The conditions are AND-ed.
struct Query<T: Queryable>: Sendable {
    let conditions: [QueryCondition<T>]

    init(_ conditions: [QueryCondition<T>] = []) {
        self.conditions = conditions
    }
}

enum QueryCondition<T: Queryable>: Sendable {
    case equal(field: T.Field, value: UUID)
}
