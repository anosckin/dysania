import CoreData
@testable import Dysania
import Foundation
import Testing

/// The schema is in people's databases, so a mistake here can lose their alarms.
struct DataModelTests {
    private static let folder = Bundle.main.url(forResource: "Dysania", withExtension: "momd")!

    /// "Dysania", "Dysania 2" and so on, oldest first.
    private static let versions: [String] = {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension == "mom" }
            .map { $0.deletingPathExtension().lastPathComponent }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }()

    private static func model(_ version: String) throws -> NSManagedObjectModel {
        try #require(NSManagedObjectModel(contentsOf: folder.appending(path: "\(version).mom")))
    }

    // MARK: - Versions

    /// Xcode has switched it back to an older one by itself.
    @Test func theAppUsesTheNewestVersion() throws {
        let newest = try #require(Self.versions.last)
        #expect(Self.versions.count >= 9)
        let used = CoreDataStack(inMemory: true).container.managedObjectModel
        #expect(try used.entityVersionHashesByName == Self.model(newest).entityVersionHashesByName)
    }

    /// A database made with one can't be opened after that version is edited. Add a
    /// new version instead.
    @Test func aVersionThatIsOutThereNeverChanges() throws {
        let alarm = "92pzc0hVRlhscEmsQxeoKL//zaDNtqwWNtoW4ic2d7A="
        let config = "7lsKmZt6kAMPcb8o6qAw/kVDQEG5Kl6l1wh8+4xKE+M="
        let hints = "EteLYbxR9Abdjpo06QvN6WobB6W3YApl+P02BGFPKkQ="
        let puzzles = "3m/lqrbbowHVyyB9SXDaYlXRhlAdXBZwpx5HMZcqcys="
        let alarmWithName = "asVJX2HL0IkauLcX9j7zDys+Tp4sSrk++1LQxWIyF/g="
        let puzzlesThatTurnOff = "VUTGUu4bZkT1HHP9Hxxnl2Ujtesr0jrdjaXpTadR1EU="
        let standards = "is6aE9185XyOqcYJwcesPzjCopYK43pn1ntjDTtBatc="
        let puzzlesWithOwnAmounts = "MKhFlWEO39U0hlXM6BVPkQWqrIF12JDOdnZ2O3MB+Kw="
        #expect(try hashes("Dysania") == ["CDAlarm": alarm, "CDRingConfig": config])
        #expect(try hashes("Dysania 2") == ["CDAlarm": alarm, "CDRingConfig": config, "CDVolumeHints": hints])
        #expect(try hashes("Dysania 3") == [
            "CDAlarm": alarm, "CDRingConfig": config, "CDVolumeHints": hints, "CDPuzzleSettings": puzzles
        ])
        #expect(try hashes("Dysania 4") == [
            "CDAlarm": alarm, "CDRingConfig": config, "CDVolumeHints": hints, "CDPuzzleSettings": puzzlesWithOwnAmounts
        ])
        #expect(try hashes("Dysania 5") == [
            "CDAlarm": alarmWithName, "CDRingConfig": config, "CDVolumeHints": hints, "CDPuzzleSettings": puzzlesWithOwnAmounts
        ])
        #expect(try hashes("Dysania 6") == [
            "CDAlarm": alarmWithName, "CDRingConfig": config, "CDVolumeHints": hints, "CDPuzzleSettings": puzzlesWithOwnAmounts,
            "CDStandardConfigs": standards
        ])
        #expect(try hashes("Dysania 8") == [
            "CDAlarm": alarmWithName, "CDRingConfig": config, "CDVolumeHints": hints, "CDPuzzleSettings": puzzlesThatTurnOff,
            "CDStandardConfigs": "rVlImEEcCkKSkfO96ivoFbCC5yF8l0WgUnVv1S9hSeE="
        ])
        #expect(try hashes("Dysania 7") == [
            "CDAlarm": alarmWithName, "CDRingConfig": config, "CDVolumeHints": hints, "CDPuzzleSettings": puzzlesThatTurnOff,
            "CDStandardConfigs": standards
        ])
    }

    private func hashes(_ version: String) throws -> [String: String] {
        try Self.model(version).entityVersionHashesByName.mapValues { $0.base64EncodedString() }
    }

    // MARK: - Opening an older database

    @Test(arguments: versions.dropLast())
    func anOlderDatabaseOpensWithItsAlarms(version: String) async throws {
        let file = try DatabaseFile()

        let configId = UUID()
        // An alarm from before they had names has none.
        let severe = Alarm.sample(
            upBy: .at(5, 30), weekdays: [.sunday, .monday, .saturday], plan: .severity(.severe), rings: [60, 0],
            turnedOnAt: Calendar.dublin.at(3, 9, 22), quietUntil: Calendar.dublin.at(3, 10, 5, 30)
        )
        let using = Alarm.sample(upBy: .at(7), plan: .config(id: configId), rings: [15, 0], turnedOnAt: nil)
        // As plain values, because the app's own classes belong to the newest version.
        try write(to: file.url, version: version, rows: [
            ("CDAlarm", [
                "id": severe.id, "upByMinutes": 330, "weekdays": 0b1000_0110, "rings": [60, 0], "severity": "severe",
                "turnedOnAt": severe.turnedOnAt!, "quietUntil": severe.quietUntil!
            ]),
            ("CDAlarm", ["id": using.id, "upByMinutes": 420, "weekdays": 0, "rings": [15, 0], "configId": configId]),
            ("CDRingConfig", ["id": configId, "name": "No Excuses", "rings": [15, 0]])
        ])

        let local = try LocalDataSource(stack: file.open())
        #expect(try await AlarmRepository.live(local: local).fetchAll() == [severe, using])
        #expect(try await RingConfigRepository.live(local: local).fetchAll() == [RingConfig(id: configId, name: "No Excuses", rings: [15, 0])])
        // What the old version didn't have can be saved now.
        try await VolumeHintsRepository.live(local: local).showTip()
        let standards = StandardConfigsRepository.live(local: local)
        #expect(try await standards.fetch().kept == Severity.allCases)
        try await standards.removeUpdatingAlarms(.mild, [])
        #expect(try await standards.fetch().kept == [.standard, .severe])
        let tips = SiriTipRepository.live(local: local)
        try await tips.markUsed()
        var tip = await tips.tipStream().makeAsyncIterator()
        #expect(try await tip.next()?.wasUsed == true)
        try await standards.setNewAlarmPlan(.config(id: configId))
        #expect(try await standards.fetch().pickedForNewAlarms == .config(id: configId))
        #expect(try await PuzzleSettingsRepository.live(local: local).openMorning(.now).left == PuzzleSettings.defaultValue.amount)
    }

    /// From before a puzzle could have its own amount.
    @Test func thePuzzlesOfVersionThreeStay() async throws {
        let file = try DatabaseFile()
        try write(to: file.url, version: "Dysania 3", rows: [
            ("CDPuzzleSettings", ["id": PuzzleSettings.singletonId, "kinds": ["oneLine", "whichSide"], "amount": 4, "lastKind": "oneLine"])
        ])

        let puzzles = try PuzzleSettingsRepository.live(local: LocalDataSource(stack: file.open()))
        var stream = await puzzles.settingsStream().makeAsyncIterator()
        #expect(try await stream.next() == PuzzleSettings(
            isOn: true, kinds: [.oneLine, .whichSide], amount: 4, ownAmounts: [:], lastKind: .oneLine, startedAt: nil, solved: 0
        ))
        try await puzzles.setOwnAmount(.whichSide, 1)
        #expect(try await puzzles.openMorning(.now) == PuzzleMorning(kind: .whichSide, left: 1))
    }

    /// From before they could be turned off.
    @Test func thePuzzlesOfVersionSixStayOn() async throws {
        let file = try DatabaseFile()
        try write(to: file.url, version: "Dysania 6", rows: [
            ("CDPuzzleSettings", ["id": PuzzleSettings.singletonId, "kinds": ["oneLine"], "amount": 4])
        ])

        let puzzles = try PuzzleSettingsRepository.live(local: LocalDataSource(stack: file.open()))
        #expect(try await puzzles.fetch().isOn)
        try await puzzles.setOn(false)
        #expect(try await !puzzles.fetch().isOn)
    }

    private func write(to file: URL, version: String, rows: [(entity: String, values: [String: Any])]) throws {
        let model = try Self.model(version)
        model.entities.forEach { $0.managedObjectClassName = "NSManagedObject" }
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        let store = try coordinator.addPersistentStore(type: .sqlite, at: file)
        let context = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        // Safe to pass in, because this waits for it.
        nonisolated(unsafe) let rows = rows
        try context.performAndWait {
            for row in rows {
                let object = NSEntityDescription.insertNewObject(forEntityName: row.entity, into: context)
                object.setValuesForKeys(row.values)
            }
            try context.save()
        }
        try coordinator.remove(store)
    }
}
