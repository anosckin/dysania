import CoreData
import Foundation

protocol LocalDataSourceProtocol: Actor {
    // Generic persistence (collections).
    // Reads throw when the store can't be read, so `nil` and `[]` only ever
    // mean "not there", never "we couldn't look".
    func fetchOne<T: PersistableModel>(_: T.Type, id: UUID) async throws -> T?
    func fetchAll<T: PersistableModel>(
        _: T.Type,
        matching query: Query<T>,
        sortedBy field: T.Field,
        ascending: Bool
    ) async throws -> [T]
    /// All or nothing: every value is stored in one save, or none are.
    func upsertTogether(_ values: [any PersistableModel]) async throws
    /// Reads, changes and stores the row in one step, so two changes at once
    /// can't undo each other. A row that is gone stays gone.
    func update<T: PersistableModel>(_: T.Type, id: UUID, change: @escaping @Sendable (inout T) -> Void) async throws
    /// Deletes the row and stores the values in the same save.
    func delete(_: (some PersistableModel).Type, id: UUID, storing values: [any PersistableModel]) async throws

    // Generic observation (FRC-backed). Throws when the rows can't be read.
    func observeAll<T: PersistableModel>(_: T.Type, sortedBy field: T.Field, ascending: Bool) -> AsyncThrowingStream<[T], Error>

    // Generic singleton API (one row, fixed UUID).
    // A missing row reads as `T.defaultValue`.
    func updateSingleton<T: PersistableSingleton>(_: T.Type, change: @escaping @Sendable (inout T) -> Void) async throws
    func observeSingleton<T: PersistableSingleton>(_: T.Type) -> AsyncThrowingStream<T, Error>
}

extension LocalDataSourceProtocol {
    func fetchAll<T: PersistableModel>(_: T.Type, sortedBy field: T.Field, ascending: Bool) async throws -> [T] {
        try await fetchAll(T.self, matching: Query(), sortedBy: field, ascending: ascending)
    }

    func upsert(_ value: some PersistableModel) async throws {
        try await upsertTogether([value])
    }

    func delete<T: PersistableModel>(_: T.Type, id: UUID) async throws {
        try await delete(T.self, id: id, storing: [])
    }
}

actor LocalDataSource: LocalDataSourceProtocol {
    /// Accessed only via context.perform; the queue makes access safe.
    private let context: NSManagedObjectContext

    init(stack: CoreDataStack = .shared) {
        context = stack.newBackgroundContext()
    }

    // MARK: - Generic persistence helpers

    func fetchOne<T: PersistableModel>(_: T.Type, id: UUID) async throws -> T? {
        try await context.perform { [context] in
            try Self.row(T.self, id: id, in: context).map(T.map)
        }
    }

    func fetchAll<T: PersistableModel>(
        _: T.Type,
        matching query: Query<T>,
        sortedBy field: T.Field,
        ascending: Bool
    ) async throws -> [T] {
        try await context.perform { [context] in
            let request = NSFetchRequest<T.CDEntity>(entityName: T.entityName)
            request.predicate = query.toNSPredicate()
            request.sortDescriptors = Self.sortDescriptors(T.self, by: field, ascending: ascending)
            return try context.fetch(request).map(T.map)
        }
    }

    func upsertTogether(_ values: [any PersistableModel]) async throws {
        try await write { context in
            for value in values {
                try Self.apply(value, in: context)
            }
        }
    }

    func update<T: PersistableModel>(
        _: T.Type,
        id: UUID,
        change: @escaping @Sendable (inout T) -> Void
    ) async throws {
        try await write { context in
            guard let row = try Self.row(T.self, id: id, in: context) else { return }
            var value = T.map(row)
            change(&value)
            T.apply(value, to: row)
        }
    }

    func delete<T: PersistableModel>(_: T.Type, id: UUID, storing values: [any PersistableModel]) async throws {
        try await write { context in
            if let row = try Self.row(T.self, id: id, in: context) {
                context.delete(row)
            }
            for value in values {
                try Self.apply(value, in: context)
            }
        }
    }

    /// Everything the change does is stored in one save, or none of it is.
    private func write(_ change: @escaping @Sendable (NSManagedObjectContext) throws -> Void) async throws {
        try await context.perform { [context] in
            do {
                try change(context)
                guard context.hasChanges else { return }
                try context.save()
            } catch {
                context.rollback()
                throw error
            }
        }
    }

    /// Updates the row with the value's id, or inserts it. Doesn't save.
    private static func apply<T: PersistableModel>(_ value: T, in context: NSManagedObjectContext) throws {
        let existing = try row(T.self, id: value.id, in: context)
        T.apply(value, to: existing ?? T.CDEntity(context: context))
    }

    private static func row<T: PersistableModel>(
        _: T.Type,
        id: UUID,
        in context: NSManagedObjectContext
    ) throws -> T.CDEntity? {
        try row(T.CDEntity.self, named: T.entityName, id: id, in: context)
    }

    private static func row<Row: NSManagedObject>(
        _: Row.Type,
        named entityName: String,
        id: UUID,
        in context: NSManagedObjectContext
    ) throws -> Row? {
        let request = NSFetchRequest<Row>(entityName: entityName)
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    /// The id settles ties, so the order never changes between reads.
    private static func sortDescriptors<T: PersistableModel>(
        _: T.Type,
        by field: T.Field,
        ascending: Bool
    ) -> [NSSortDescriptor] {
        [
            NSSortDescriptor(key: T.attributeName(for: field), ascending: ascending),
            NSSortDescriptor(key: "id", ascending: true)
        ]
    }

    // MARK: - Generic observation (FRC)

    nonisolated func observeAll<T: PersistableModel>(
        _: T.Type,
        sortedBy field: T.Field,
        ascending: Bool
    ) -> AsyncThrowingStream<[T], Error> {
        AsyncThrowingStream { continuation in
            let observer = FRCObserver<T.CDEntity>(
                context: context,
                entityName: T.entityName,
                sortDescriptors: Self.sortDescriptors(T.self, by: field, ascending: ascending),
                onUpdate: { rows in continuation.yield(rows.map(T.map)) },
                onFailure: { error in continuation.finish(throwing: error) }
            )
            observer.start()
            continuation.onTermination = { _ in observer.detach() }
        }
    }

    // MARK: - Generic singleton API

    func updateSingleton<T: PersistableSingleton>(
        _: T.Type,
        change: @escaping @Sendable (inout T) -> Void
    ) async throws {
        try await write { context in
            let existing = try Self.row(T.CDEntity.self, named: T.entityName, id: T.singletonId, in: context)
            var value = existing.map(T.map) ?? T.defaultValue
            change(&value)
            T.apply(value, to: existing ?? T.CDEntity(context: context))
        }
    }

    nonisolated func observeSingleton<T: PersistableSingleton>(_: T.Type) -> AsyncThrowingStream<T, Error> {
        AsyncThrowingStream { continuation in
            let observer = FRCObserver<T.CDEntity>(
                context: context,
                entityName: T.entityName,
                sortDescriptors: [NSSortDescriptor(key: "id", ascending: true)],
                onUpdate: { rows in continuation.yield(rows.first.map(T.map) ?? T.defaultValue) },
                onFailure: { error in continuation.finish(throwing: error) }
            )
            observer.start()
            continuation.onTermination = { _ in observer.detach() }
        }
    }
}

// MARK: - FRC observer

/// Reports the rows now and after every change. The callbacks run on the
/// context's queue, so they can read the rows but must not pass them on.
private final class FRCObserver<Row: NSManagedObject>: NSObject, NSFetchedResultsControllerDelegate, @unchecked Sendable {
    private let frc: NSFetchedResultsController<Row>
    private let onUpdate: @Sendable ([Row]) -> Void
    private let onFailure: @Sendable (Error) -> Void

    init(
        context: NSManagedObjectContext,
        entityName: String,
        sortDescriptors: [NSSortDescriptor],
        onUpdate: @escaping @Sendable ([Row]) -> Void,
        onFailure: @escaping @Sendable (Error) -> Void
    ) {
        let request = NSFetchRequest<Row>(entityName: entityName)
        request.sortDescriptors = sortDescriptors
        frc = NSFetchedResultsController(
            fetchRequest: request,
            managedObjectContext: context,
            sectionNameKeyPath: nil,
            cacheName: nil
        )
        self.onUpdate = onUpdate
        self.onFailure = onFailure
        super.init()
        frc.delegate = self
    }

    func start() {
        frc.managedObjectContext.perform {
            do {
                try self.frc.performFetch()
                self.emit()
            } catch {
                self.onFailure(error)
            }
        }
    }

    func detach() {
        frc.managedObjectContext.perform {
            self.frc.delegate = nil
        }
    }

    nonisolated func controllerDidChangeContent(_: NSFetchedResultsController<NSFetchRequestResult>) {
        emit()
    }

    private func emit() {
        onUpdate(frc.fetchedObjects ?? [])
    }
}
