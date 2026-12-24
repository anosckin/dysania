import CoreData
import Foundation

extension Query where T: PersistableModel {
    func toNSPredicate() -> NSPredicate {
        NSCompoundPredicate(andPredicateWithSubpredicates: conditions.map { condition in
            switch condition {
            case let .equal(field, value):
                NSPredicate(format: "%K == %@", T.attributeName(for: field), value as CVarArg)
            }
        })
    }
}
