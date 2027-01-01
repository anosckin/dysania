@testable import Dysania
import Foundation

/// The app without its screens: a database of its own in memory, a clock that stands
/// still, and iOS played by a fake.
struct TestApp {
    let clock: TestClock
    let ios: FakeIOS
    let alarms: AlarmRepository
    let configs: RingConfigRepository
    let standards: StandardConfigsRepository
    let hints: VolumeHintsRepository
    let puzzleSettings: PuzzleSettingsRepository
    let siriTip: SiriTipRepository
    let service: AlarmService
    let configService: ConfigService
    let puzzles: PuzzleService

    init(at now: Date, calendar: Calendar = .dublin) {
        let local = LocalDataSource(stack: CoreDataStack(inMemory: true))
        clock = TestClock(now, calendar: calendar)
        ios = FakeIOS(clock: clock)
        alarms = .live(local: local)
        configs = .live(local: local)
        standards = .live(local: local)
        hints = .live(local: local)
        puzzleSettings = .live(local: local)
        siriTip = .live(local: local)
        service = .live(
            alarmRepository: alarms, configRepository: configs, standardRepository: standards, puzzleRepository: puzzleSettings,
            alarmKit: ios.client, time: clock.client
        )
        configService = .live(
            alarms: service, alarmRepository: alarms, configRepository: configs, standardRepository: standards, time: clock.client
        )
        puzzles = .live(settingsRepository: puzzleSettings, alarmRepository: alarms, time: clock.client)
    }

    /// The same database, with something about iOS or the storage changed.
    func service(
        alarms: AlarmRepository? = nil,
        configs: RingConfigRepository? = nil,
        puzzles: PuzzleSettingsRepository? = nil,
        alarmKit: AlarmKitClient? = nil
    ) -> AlarmService {
        .live(
            alarmRepository: alarms ?? self.alarms,
            configRepository: configs ?? self.configs,
            standardRepository: standards,
            puzzleRepository: puzzles ?? puzzleSettings,
            alarmKit: alarmKit ?? ios.client,
            time: clock.client
        )
    }

    /// The same, for the configs.
    func configService(
        alarms: AlarmRepository? = nil,
        configs: RingConfigRepository? = nil,
        alarmKit: AlarmKitClient? = nil
    ) -> ConfigService {
        .live(
            alarms: service(alarms: alarms, configs: configs, alarmKit: alarmKit),
            alarmRepository: alarms ?? self.alarms,
            configRepository: configs ?? self.configs,
            standardRepository: standards,
            time: clock.client
        )
    }
}
