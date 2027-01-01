@testable import Dysania
import Foundation
import Synchronization
import Testing

/// The configs in Settings. The alarm rings at 6:50, 6:55 and 7:00 on 10 March in Dublin.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct ConfigSectionViewModelTests {
    private let app = TestApp(at: Calendar.dublin.at(3, 9, 22))
    private let config = RingConfig(id: UUID(), name: "No Excuses", rings: [10, 5, 0])

    private func section(
        configs: RingConfigRepository? = nil,
        standards: StandardConfigsRepository? = nil,
        service: ConfigService? = nil
    ) -> ConfigSectionViewModel {
        ConfigSectionViewModel(
            configRepository: configs ?? app.configs,
            standardRepository: standards ?? app.standards,
            service: service ?? app.configService
        )
    }

    private func loaded(_ section: ConfigSectionViewModel) async throws {
        await section.setup()
        try #require(title(section) == nil)
    }

    private func title(_ section: ConfigSectionViewModel) -> String? {
        if case let .error(error) = section.viewState { error.title } else { nil }
    }

    // MARK: - Loading

    @Test func itLoadsAndFollowsTheConfigs() async throws {
        let soft = RingConfig(id: UUID(), name: "Soft Start", rings: [0])
        try await app.configService.save(soft)
        let section = section()
        try await loaded(section)
        #expect(section.configs == [soft])
        try await app.configService.save(config)
        try await eventually("the new config") { section.configs == [config, soft] }
        try await app.configService.delete(soft.id)
        try await eventually("the config to go") { section.configs == [config] }
    }

    @Test func itLoadsOnlyOnce() async {
        let reads = Mutex(0)
        var configs = app.configs
        configs.fetchAll = { reads.withLock { $0 += 1 }; return [] }
        let section = section(configs: configs)
        await section.setup()
        await section.setup()
        #expect(reads.withLock { $0 } == 1)
    }

    @Test func whatCantBeReadIsReported() async {
        var configs = RingConfigRepository.unexpected
        configs.fetchAll = { throw Broken() }
        var standards = StandardConfigsRepository.unexpected
        standards.fetch = { throw Broken() }
        for blind in [section(configs: configs), section(configs: .unexpected, standards: standards)] {
            await blind.setup()
            #expect(title(blind) == "Couldn't Load Your Settings")
        }
    }

    @Test func whatBreaksLaterIsReportedToo() async throws {
        var configs = app.configs
        configs.configsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        var standards = app.standards
        standards.standardsStream = { AsyncThrowingStream { $0.finish(throwing: Broken()) } }
        for broken in [section(configs: configs), section(standards: standards)] {
            await broken.setup()
            try await eventually("the error") { title(broken) == "Couldn't Load Your Settings" }
        }
    }

    @Test func itStopsFollowingWhenItsGone() async throws {
        let ended = Mutex(0)
        var configs = app.configs
        configs.configsStream = { AsyncThrowingStream { $0.onTermination = { _ in ended.withLock { $0 += 1 } } } }
        var standards = app.standards
        standards.standardsStream = { AsyncThrowingStream { $0.onTermination = { _ in ended.withLock { $0 += 1 } } } }
        var section: ConfigSectionViewModel? = section(configs: configs, standards: standards)
        await section?.setup()
        weak let gone = section
        section = nil
        try await eventually("the section to go") { gone == nil }
        try await eventually("the streams to end") { ended.withLock { $0 } == 2 }
    }

    // MARK: - Configs

    @Test func theEditorOpensForANewConfigOrThatOne() {
        let section = section()
        section.presentEdit(id: config.id)
        #expect(section.isPresentingConfigEditor && section.editingConfigId == config.id)
        section.isPresentingConfigEditor = false
        section.presentNewConfig()
        #expect(section.isPresentingConfigEditor && section.editingConfigId == nil)
    }

    @Test func aBuiltInConfigOpensTooButNotStandard() {
        let section = section()
        section.presentEdit(.standard)
        #expect(!section.isPresentingConfigEditor)
        section.presentEdit(.mild)
        #expect(section.isPresentingConfigEditor && section.editingStandard == .mild && section.editingConfigId == nil)
        section.isPresentingConfigEditor = false
        section.presentEdit(id: config.id)
        #expect(section.editingStandard == nil)
    }

    @Test func deletingAConfigKeepsTheRingsOfItsAlarms() async throws {
        let alarm = Alarm.sample(plan: .config(id: config.id), turnedOnAt: app.clock.now)
        try await app.configService.save(config)
        try await app.service.saveAlarm(alarm)
        let section = section()
        await section.delete(config)
        #expect(try await app.configs.fetchAll().isEmpty)
        #expect(try await app.alarms.fetch(alarm.id)?.rings == [10, 5, 0])
        #expect(section.alertError == nil)
    }

    @Test(arguments: [(.notSaved, "Couldn't Delete No Excuses"), (.active, "Can't Change No Excuses Yet")] as [(AlarmServiceError, String)])
    func aConfigThatIsStillThereSaysWhy(error: AlarmServiceError, title: String) async {
        let section = section(service: failing(with: error))
        await section.delete(config)
        #expect(section.alertError?.title == title)
    }

    /// It's gone, and its alarms keep the rings that iOS already has.
    @Test(arguments: [.tooManyRings, .notScheduled] as [AlarmServiceError])
    func aDeletedConfigHasNothingToReport(error: AlarmServiceError) async {
        let section = section(service: failing(with: error))
        await section.delete(config)
        #expect(section.alertError == nil)
    }

    @Test func theBuiltInConfigsComeFirstAndCanBeRemoved() async throws {
        let section = section()
        try await loaded(section)
        #expect(section.standards == [.standard, .mild, .severe])
        await section.remove(.mild)
        try await eventually("mild to go") { section.standards == [.standard, .severe] }
        #expect(section.alertError == nil)
    }

    @Test func theOnesThatWereRemovedStayRemoved() async throws {
        try await app.configService.removeStandard(.severe)
        let section = section()
        try await loaded(section)
        #expect(section.standards == [.standard, .mild])
    }

    // MARK: - What new alarms start with

    @Test func newAlarmsStartWithWhatIsPicked() async throws {
        try await app.configService.save(config)
        let section = section()
        try await loaded(section)
        #expect(section.newAlarmPlan == .severity(.standard))
        await section.setNewAlarmPlan(.config(id: config.id))
        try await eventually("the pick") { section.newAlarmPlan == .config(id: config.id) }
        #expect(section.alertError == nil)
    }

    @Test func newAlarmsGoBackToStandardWhenTheirConfigIsDeleted() async throws {
        try await app.configService.save(config)
        try await app.standards.setNewAlarmPlan(.config(id: config.id))
        let section = section()
        try await loaded(section)
        #expect(section.newAlarmPlan == .config(id: config.id))
        await section.delete(config)
        try await eventually("standard") { section.newAlarmPlan == .severity(.standard) }
    }

    @Test func aPickThatIsNotSavedSaysWhatNewAlarmsStillStartWith() async throws {
        var standards = app.standards
        standards.setNewAlarmPlan = { _ in throw Broken() }
        let section = section(standards: standards)
        try await loaded(section)
        await section.setNewAlarmPlan(.severity(.severe))
        #expect(section.alertError?.title == "Couldn't Change the Default")
        #expect(section.alertError?.message == "It's still Standard. Try picking it again.")
        #expect(section.newAlarmPlan == .severity(.standard))
    }

    @Test(arguments: [(.notSaved, "Couldn't Delete Mild"), (.active, "Can't Change Mild Yet")] as [(AlarmServiceError, String)])
    func aBuiltInConfigThatIsStillThereSaysWhy(error: AlarmServiceError, title: String) async {
        let section = section(service: failing(with: error))
        await section.remove(.mild)
        #expect(section.alertError?.title == title)
    }

    private func failing(with error: AlarmServiceError) -> ConfigService {
        var service = ConfigService.unexpected
        service.removeStandard = { _ async throws(AlarmServiceError) in throw error }
        service.delete = { _ async throws(AlarmServiceError) in throw error }
        return service
    }
}
