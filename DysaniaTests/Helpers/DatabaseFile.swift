import CoreData
@testable import Dysania
import Foundation
import SQLite3

/// A database in a real file, for what an empty one in memory can't do. Closed and
/// deleted when the test is done with it.
final class DatabaseFile {
    let url: URL
    private var stack: CoreDataStack?

    init() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        url = folder.appending(path: "Dysania.sqlite")
    }

    /// The app's own stack, with this file in place of the empty database for tests.
    func open() throws -> CoreDataStack {
        let stack = CoreDataStack(inMemory: true)
        self.stack = stack
        try close()
        stack.container.persistentStoreDescriptions = [NSPersistentStoreDescription(url: url)]
        var failure: Error?
        stack.container.loadPersistentStores { _, error in failure = error }
        if let failure { throw failure }
        return stack
    }

    /// Takes every table away behind the stack's back, so nothing can be read.
    func breakTables() {
        var database: OpaquePointer?
        sqlite3_open(url.path, &database)
        for table in ["ZCDALARM", "ZCDRINGCONFIG", "ZCDVOLUMEHINTS", "ZCDPUZZLESETTINGS"] {
            sqlite3_exec(database, "DROP TABLE \(table)", nil, nil, nil)
        }
        sqlite3_close(database)
    }

    private func close() throws {
        guard let coordinator = stack?.container.persistentStoreCoordinator else { return }
        try coordinator.persistentStores.forEach(coordinator.remove)
    }

    deinit {
        try? close()
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}
