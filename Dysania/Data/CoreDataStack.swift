import CoreData
import Foundation

final class CoreDataStack: @unchecked Sendable {
    static let shared = CoreDataStack()

    /// Loaded once and shared. With a second copy, Core Data can't tell which one
    /// a class like `CDAlarm` belongs to. Safe from any thread, because nothing
    /// changes it after that.
    private nonisolated(unsafe) static let model = loadModel()

    let container: NSPersistentContainer

    /// In memory is for tests. Each of those starts empty and never touches the
    /// real file.
    init(inMemory: Bool = false) {
        container = NSPersistentContainer(name: "Dysania", managedObjectModel: Self.model)
        if inMemory {
            // Still SQLite, so it behaves like the real one.
            container.persistentStoreDescriptions = [NSPersistentStoreDescription(url: URL(filePath: "/dev/null"))]
        }
        container.loadPersistentStores { _, error in
            if let error {
                fatalError("CoreData failed to load persistent stores: \(error)")
            }
        }
    }

    func newBackgroundContext() -> NSManagedObjectContext {
        let ctx = container.newBackgroundContext()
        ctx.mergePolicy = NSMergePolicy(merge: .mergeByPropertyObjectTrumpMergePolicyType)
        return ctx
    }

    private static func loadModel() -> NSManagedObjectModel {
        guard let url = Bundle.main.url(forResource: "Dysania", withExtension: "momd"),
              let model = NSManagedObjectModel(contentsOf: url)
        else {
            fatalError("The Dysania data model is missing from the app")
        }
        return model
    }
}
