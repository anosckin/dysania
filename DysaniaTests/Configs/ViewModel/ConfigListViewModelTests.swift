@testable import Dysania
import Foundation
import Synchronization
import Testing

@MainActor @Suite(.timeLimit(.minutes(1)))
struct ConfigListViewModelTests {
    private let app = TestApp(at: Calendar.dublin.at(3, 10, 5))
    private let config = RingConfig(id: UUID(), name: "No Excuses", rings: [10, 5, 0])

    private func list(configs: RingConfigRepository? = nil, service: AlarmService? = nil) -> ConfigListViewModel {
        ConfigListViewModel(repository: configs ?? app.configs, service: service ?? app.service)
    }

    private func error(of list: ConfigListViewModel) -> UserFacingError? {
        if case let .error(error) = list.viewState { error } else { nil }
    }

    @Test func itLoadsAndFollowsTheConfigs() async throws {
        let soft = RingConfig(id: UUID(), name: "Soft Start", rings: [0])
        try await app.service.saveConfig(soft)
        let list = list()
        await list.setup()
        #expect(list.configs == [soft])
        try await app.service.saveConfig(config)
        try await eventually("the new config") { list.configs == [config, soft] }
        try await app.service.deleteConfig(soft.id)
        try await eventually("the config to go") { list.configs == [config] }
    }

    @Test func itLoadsOnlyOnce() async {
        let reads = Mutex(0)
        var configs = app.configs
        configs.fetchAll = { reads.withLock { $0 += 1 }; return [] }
        let list = list(configs: configs)
        await list.setup()
        await list.setup()
        #expect(reads.withLock { $0 } == 1)
    }

    @Test func aListThatCantBeReadSaysSo() async throws {
        var unreadable = RingConfigRepository.unexpected
        unreadable.fetchAll = { throw Broken() }
        var breaking = app.configs
        breaking.configsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        for list in [list(configs: unreadable), list(configs: breaking)] {
            await list.setup()
            try await eventually("the error") { error(of: list)?.title == "Couldn't Load Your Configs" }
        }
    }

    @Test func itStopsFollowingWhenItsGone() async throws {
        let hasEnded = Mutex(false)
        var configs = app.configs
        configs.configsStream = { AsyncThrowingStream { $0.onTermination = { _ in hasEnded.withLock { $0 = true } } } }
        var list: ConfigListViewModel? = list(configs: configs)
        await list?.setup()
        weak let gone = list
        list = nil
        try await eventually("the list to go") { gone == nil }
        try await eventually("the stream to end") { hasEnded.withLock { $0 } }
    }

    @Test func theEditorOpensForANewConfigOrThatOne() {
        let list = list()
        list.presentEdit(id: config.id)
        #expect(list.isPresentingEditor && list.editingConfigId == config.id)
        list.isPresentingEditor = false
        list.presentNewConfig()
        #expect(list.isPresentingEditor && list.editingConfigId == nil)
    }

    // MARK: - Deleting

    @Test func deletingKeepsTheRingsOfItsAlarms() async throws {
        let alarm = Alarm.sample(plan: .config(id: config.id), turnedOnAt: app.clock.now)
        try await app.service.saveConfig(config)
        try await app.service.saveAlarm(alarm)
        let list = list()
        await list.delete(config)
        #expect(try await app.configs.fetchAll().isEmpty)
        #expect(try await app.alarms.fetch(alarm.id)?.rings == [10, 5, 0])
        #expect(list.alertError == nil)
    }

    @Test(arguments: [(.notSaved, "Couldn't Delete No Excuses"), (.active, "Can't Change No Excuses Yet")] as [(AlarmServiceError, String)])
    func aConfigThatIsStillThereSaysWhy(error: AlarmServiceError, title: String) async {
        let list = list(service: failing(with: error))
        await list.delete(config)
        #expect(list.alertError?.title == title)
    }

    /// It's gone, and its alarms keep the rings that iOS already has.
    @Test(arguments: [.tooManyRings, .notScheduled] as [AlarmServiceError])
    func aDeletedConfigHasNothingToReport(error: AlarmServiceError) async {
        let list = list(service: failing(with: error))
        await list.delete(config)
        #expect(list.alertError == nil)
    }

    private func failing(with error: AlarmServiceError) -> AlarmService {
        var service = AlarmService.unexpected
        service.deleteConfig = { _ async throws(AlarmServiceError) in throw error }
        return service
    }
}
