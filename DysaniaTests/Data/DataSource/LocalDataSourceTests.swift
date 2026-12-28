import CoreData
@testable import Dysania
import Foundation
import Testing

@Suite(.timeLimit(.minutes(1)))
struct LocalDataSourceTests {
    private let stack: CoreDataStack
    private let local: LocalDataSource

    init() {
        stack = CoreDataStack(inMemory: true)
        local = LocalDataSource(stack: stack)
    }

    private func config(_ name: String, id: UUID = UUID()) -> RingConfig {
        RingConfig(id: id, name: name, rings: [10, 0])
    }

    private func all() async throws -> [RingConfig] {
        try await local.fetchAll(RingConfig.self, sortedBy: .name, ascending: true)
    }

    // MARK: - Reading

    @Test func whatIsntThereIsNilOrEmpty() async throws {
        #expect(try await local.fetchOne(RingConfig.self, id: UUID()) == nil)
        #expect(try await all().isEmpty)
    }

    @Test func rowsComeInOrder() async throws {
        let first = config("A"), second = config("B"), third = config("C")
        try await local.upsertTogether([third, first, second])
        #expect(try await all() == [first, second, third])
        #expect(try await local.fetchAll(RingConfig.self, sortedBy: .name, ascending: false) == [third, second, first])
        #expect(try await local.fetchOne(RingConfig.self, id: second.id) == second)
    }

    @Test func rowsThatTieAreAlwaysInTheSameOrder() async throws {
        let configs = (0 ..< 20).map { _ in config("Same") }
        try await local.upsertTogether(configs)
        let order = try await all()
        for config in configs.shuffled() {
            try await local.upsert(config)
        }
        #expect(try await all() == order)
        #expect(Set(order) == Set(configs))
    }

    @Test func readingThrowsWhenTheFileCantBeRead() async throws {
        let file = try DatabaseFile()
        let local = try LocalDataSource(stack: file.open())
        file.breakTables()
        await #expect(throws: (any Error).self) {
            try await local.fetchAll(RingConfig.self, sortedBy: .name, ascending: true)
        }
        await #expect(throws: (any Error).self) { try await local.fetchOne(RingConfig.self, id: UUID()) }
    }

    // MARK: - Writing

    @Test func savingAgainChangesTheSameRow() async throws {
        let id = UUID()
        try await local.upsert(config("Before", id: id))
        try await local.upsert(config("After", id: id))
        #expect(try await all() == [config("After", id: id)])
    }

    @Test func anUpdateChangesOnlyItsRow() async throws {
        let first = config("A"), second = config("B")
        try await local.upsertTogether([first, second])
        try await local.update(RingConfig.self, id: first.id) { $0.rings = [5] }
        #expect(try await local.fetchOne(RingConfig.self, id: first.id)?.rings == [5])
        #expect(try await local.fetchOne(RingConfig.self, id: second.id) == second)
    }

    @Test func aRowThatIsGoneStaysGone() async throws {
        let config = config("A")
        try await local.upsert(config)
        try await local.delete(RingConfig.self, id: config.id)
        try await local.update(RingConfig.self, id: config.id) { $0.name = "Back" }
        try await local.delete(RingConfig.self, id: config.id)
        #expect(try await all().isEmpty)
    }

    @Test func updatesAtTheSameTimeAllCount() async throws {
        let id = UUID()
        try await local.upsert(RingConfig(id: id, name: "A", rings: []))
        try await withThrowingTaskGroup { group in
            for ring in 0 ..< 50 {
                group.addTask { [local] in
                    try await local.update(RingConfig.self, id: id) { $0.rings.append(ring) }
                }
            }
            try await group.waitForAll()
        }
        #expect(try await Set(local.fetchOne(RingConfig.self, id: id)?.rings ?? []) == Set(0 ..< 50))
    }

    // MARK: - All or nothing

    @Test func whenOneValueCantBeSavedNoneAre() async throws {
        let before = config("Before")
        try await local.upsert(before)
        var changed = before
        changed.name = "Changed"
        await #expect(throws: (any Error).self) {
            try await local.upsertTogether([changed, config("New"), NamelessConfig(id: UUID())])
        }
        #expect(try await all() == [before])
        // What failed isn't still waiting for the next save.
        let next = config("Next")
        try await local.upsert(next)
        #expect(try await all() == [before, next])
    }

    @Test func aRowIsntDeletedWhenTheRestCantBeSaved() async throws {
        let config = config("A")
        try await local.upsert(config)
        await #expect(throws: (any Error).self) {
            try await local.delete(RingConfig.self, id: config.id, storing: [NamelessConfig(id: UUID())])
        }
        #expect(try await all() == [config])
    }

    @Test func deletingAndStoringHappenTogether() async throws {
        let old = config("Old"), new = config("New")
        try await local.upsert(old)
        try await local.delete(RingConfig.self, id: old.id, storing: [new])
        #expect(try await all() == [new])
    }

    // MARK: - Watching

    @Test func aStreamStartsWithWhatsThereAndFollowsEveryChange() async throws {
        let first = config("A"), second = config("B")
        try await local.upsert(second)
        var stream = local.observeAll(RingConfig.self, sortedBy: .name, ascending: true).makeAsyncIterator()
        #expect(try await stream.next() == [second])
        try await local.upsert(first)
        #expect(try await stream.next() == [first, second])
        try await local.update(RingConfig.self, id: first.id) { $0.name = "C" }
        #expect(try await stream.next()?.map(\.name) == ["B", "C"])
        try await local.delete(RingConfig.self, id: second.id)
        #expect(try await stream.next()?.map(\.name) == ["C"])
    }

    @Test func aStreamStartsEmptyWhenThereIsNothing() async throws {
        var stream = local.observeAll(RingConfig.self, sortedBy: .name, ascending: true).makeAsyncIterator()
        #expect(try await stream.next() == [])
    }

    @Test func savesTogetherAreOneChange() async throws {
        var stream = local.observeAll(RingConfig.self, sortedBy: .name, ascending: true).makeAsyncIterator()
        _ = try await stream.next()
        try await local.upsertTogether([config("A"), config("B")])
        #expect(try await stream.next()?.map(\.name) == ["A", "B"])
    }

    @Test func aStreamThrowsWhenTheFileCantBeRead() async throws {
        let file = try DatabaseFile()
        let local = try LocalDataSource(stack: file.open())
        file.breakTables()
        var configs = local.observeAll(RingConfig.self, sortedBy: .name, ascending: true).makeAsyncIterator()
        await #expect(throws: (any Error).self) { try await configs.next() }
        var hints = local.observeSingleton(VolumeHints.self).makeAsyncIterator()
        await #expect(throws: (any Error).self) { try await hints.next() }
    }

    // MARK: - Things there is one of

    @Test func whatWasNeverSavedIsItsDefault() async throws {
        var stream = local.observeSingleton(VolumeHints.self).makeAsyncIterator()
        #expect(try await stream.next() == VolumeHints.defaultValue)
    }

    @Test func thereIsOnlyEverOneRow() async throws {
        var stream = local.observeSingleton(VolumeHints.self).makeAsyncIterator()
        _ = try await stream.next()
        try await local.updateSingleton(VolumeHints.self) { $0.tip = .showing }
        #expect(try await stream.next() == VolumeHints(tip: .showing, question: .waiting))
        // It starts from what was saved, not from the default.
        try await local.updateSingleton(VolumeHints.self) { $0.question = .done }
        #expect(try await stream.next() == VolumeHints(tip: .showing, question: .done))

        let context = stack.newBackgroundContext()
        let count = try await context.perform { try context.count(for: NSFetchRequest<CDVolumeHints>(entityName: "CDVolumeHints")) }
        #expect(count == 1)
    }

    @Test func everyTestHasADatabaseOfItsOwn() async throws {
        let other = LocalDataSource(stack: CoreDataStack(inMemory: true))
        try await local.upsert(config("A"))
        #expect(try await other.fetchAll(RingConfig.self, sortedBy: .name, ascending: true).isEmpty)
    }
}

/// The database refuses a config without a name, so saving this fails.
private struct NamelessConfig: PersistableModel {
    typealias Field = RingConfig.Field

    static let entityName = RingConfig.entityName
    let id: UUID

    static func attributeName(for field: Field) -> String {
        RingConfig.attributeName(for: field)
    }

    static func map(_ cd: CDRingConfig) -> NamelessConfig {
        NamelessConfig(id: cd.id)
    }

    static func apply(_ value: NamelessConfig, to cd: CDRingConfig) {
        cd.id = value.id
        cd.rings = []
        cd.setValue(nil, forKey: "name")
    }
}
