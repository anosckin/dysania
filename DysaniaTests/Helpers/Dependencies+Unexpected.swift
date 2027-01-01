import class AlarmKit.AlarmManager
@testable import Dysania
import Foundation
import Testing

/// For a step that a test makes fail.
struct Broken: Error {}

// Every closure below fails the test when it's called. A test starts from one of
// these and replaces only what it needs.

private func notExpected<T>(_ call: String) throws -> T {
    Issue.record("\(call) wasn't expected")
    throw Broken()
}

extension AlarmRepository {
    static let unexpected = AlarmRepository(
        fetchAll: { try notExpected("AlarmRepository.fetchAll") },
        fetch: { _ in try notExpected("AlarmRepository.fetch") },
        fetchAllUsingConfig: { _ in try notExpected("AlarmRepository.fetchAllUsingConfig") },
        save: { _ in try notExpected("AlarmRepository.save") },
        saveTogether: { _ in try notExpected("AlarmRepository.saveTogether") },
        turnOn: { _, _ in try notExpected("AlarmRepository.turnOn") },
        turnOff: { _ in try notExpected("AlarmRepository.turnOff") },
        setQuietUntil: { _, _ in try notExpected("AlarmRepository.setQuietUntil") },
        delete: { _ in try notExpected("AlarmRepository.delete") },
        alarmsStream: { .unexpected("AlarmRepository.alarmsStream") }
    )
}

extension AlarmKitClient {
    static let unexpected = AlarmKitClient(
        authorizationState: {
            Issue.record("AlarmKitClient.authorizationState wasn't expected")
            return .notDetermined
        },
        requestAuthorization: { try notExpected("AlarmKitClient.requestAuthorization") },
        rings: { try notExpected("AlarmKitClient.rings") },
        schedule: { _ in try notExpected("AlarmKitClient.schedule") },
        cancel: { _ in try notExpected("AlarmKitClient.cancel") },
        stop: { _ in try notExpected("AlarmKitClient.stop") }
    )
}

extension AlarmService {
    static let unexpected = AlarmService(
        isAllowed: {
            Issue.record("AlarmService.isAllowed wasn't expected")
            return false
        },
        requestPermission: { try notExpected("AlarmService.requestPermission") },
        saveAlarm: { _ async throws(AlarmServiceError) in throw notExpected("AlarmService.saveAlarm") },
        addAlarm: { _, _, _ async throws(AlarmServiceError) in throw notExpected("AlarmService.addAlarm") },
        turnOn: { _ async throws(AlarmServiceError) in throw notExpected("AlarmService.turnOn") },
        turnOff: { _ async throws(AlarmServiceError) in throw notExpected("AlarmService.turnOff") },
        markUp: { _ async throws(AlarmServiceError) in throw notExpected("AlarmService.markUp") },
        skipNext: { _ async throws(AlarmServiceError) in throw notExpected("AlarmService.skipNext") },
        unskip: { _ async throws(AlarmServiceError) in throw notExpected("AlarmService.unskip") },
        getUp: { () async throws(AlarmServiceError) in throw notExpected("AlarmService.getUp") },
        endWakeUps: { () async throws(AlarmServiceError) in throw notExpected("AlarmService.endWakeUps") },
        delete: { _ async throws(AlarmServiceError) in throw notExpected("AlarmService.delete") },
        stopRinging: { () async throws(AlarmServiceError) in throw notExpected("AlarmService.stopRinging") },
        hasRingsLeft: { try notExpected("AlarmService.hasRingsLeft") },
        answerRing: { () async throws(AlarmServiceError) in throw notExpected("AlarmService.answerRing") },
        ringAnswers: {
            Issue.record("AlarmService.ringAnswers wasn't expected")
            return AsyncStream { $0.finish() }
        },
        isWakingSomeoneUp: { try notExpected("AlarmService.isWakingSomeoneUp") },
        sync: { () async throws(AlarmServiceError) in throw notExpected("AlarmService.sync") }
    )
}

extension ConfigService {
    static let unexpected = ConfigService(
        save: { _ async throws(AlarmServiceError) in throw notExpected("ConfigService.save") },
        delete: { _ async throws(AlarmServiceError) in throw notExpected("ConfigService.delete") },
        removeStandard: { _ async throws(AlarmServiceError) in throw notExpected("ConfigService.removeStandard") },
        replaceStandard: { _, _ async throws(AlarmServiceError) in throw notExpected("ConfigService.replaceStandard") },
        ringUpdates: { try notExpected("ConfigService.ringUpdates") },
        takeRingUpdate: { _ async throws(AlarmServiceError) in throw notExpected("ConfigService.takeRingUpdate") },
        keepFormerRings: { _ async throws(AlarmServiceError) in throw notExpected("ConfigService.keepFormerRings") }
    )
}

private func notExpected(_ call: String) -> AlarmServiceError {
    Issue.record("\(call) wasn't expected")
    return .notSaved
}

extension RingConfigRepository {
    static let unexpected = RingConfigRepository(
        fetchAll: { try notExpected("RingConfigRepository.fetchAll") },
        fetch: { _ in try notExpected("RingConfigRepository.fetch") },
        saveUpdatingAlarms: { _, _ in try notExpected("RingConfigRepository.saveUpdatingAlarms") },
        deleteUpdatingAlarms: { _, _ in try notExpected("RingConfigRepository.deleteUpdatingAlarms") },
        configsStream: { .unexpected("RingConfigRepository.configsStream") }
    )
}

extension StandardConfigsRepository {
    static let unexpected = StandardConfigsRepository(
        fetch: { try notExpected("StandardConfigsRepository.fetch") },
        removeUpdatingAlarms: { _, _ in try notExpected("StandardConfigsRepository.removeUpdatingAlarms") },
        replaceUpdatingAlarms: { _, _, _ in try notExpected("StandardConfigsRepository.replaceUpdatingAlarms") },
        setNewAlarmPlan: { _ in try notExpected("StandardConfigsRepository.setNewAlarmPlan") },
        standardsStream: { .unexpected("StandardConfigsRepository.standardsStream") }
    )
}

extension PuzzleSettingsRepository {
    static let unexpected = PuzzleSettingsRepository(
        fetch: { try notExpected("PuzzleSettingsRepository.fetch") },
        setOn: { _ in try notExpected("PuzzleSettingsRepository.setOn") },
        openMorning: { _ in try notExpected("PuzzleSettingsRepository.openMorning") },
        openMorningWithVoiceOver: { _ in try notExpected("PuzzleSettingsRepository.openMorningWithVoiceOver") },
        solveOne: { try notExpected("PuzzleSettingsRepository.solveOne") },
        closeMorning: { try notExpected("PuzzleSettingsRepository.closeMorning") },
        add: { _ in try notExpected("PuzzleSettingsRepository.add") },
        remove: { _ in try notExpected("PuzzleSettingsRepository.remove") },
        setAmount: { _ in try notExpected("PuzzleSettingsRepository.setAmount") },
        setOwnAmount: { _, _ in try notExpected("PuzzleSettingsRepository.setOwnAmount") },
        settingsStream: { .unexpected("PuzzleSettingsRepository.settingsStream") }
    )
}

extension PuzzleService {
    static let unexpected = PuzzleService(
        setOn: { _ async throws(PuzzleServiceError) in throw notExpected("PuzzleService.setOn") },
        add: { _ async throws(PuzzleServiceError) in throw notExpected("PuzzleService.add") },
        remove: { _ async throws(PuzzleServiceError) in throw notExpected("PuzzleService.remove") },
        setAmount: { _ async throws(PuzzleServiceError) in throw notExpected("PuzzleService.setAmount") },
        setOwnAmount: { _, _ async throws(PuzzleServiceError) in throw notExpected("PuzzleService.setOwnAmount") }
    )
}

private func notExpected(_ call: String) -> PuzzleServiceError {
    Issue.record("\(call) wasn't expected")
    return .notSaved
}

extension VolumeHintsRepository {
    static let unexpected = VolumeHintsRepository(
        showTip: { try notExpected("VolumeHintsRepository.showTip") },
        closeTip: { try notExpected("VolumeHintsRepository.closeTip") },
        ask: { try notExpected("VolumeHintsRepository.ask") },
        closeQuestion: { try notExpected("VolumeHintsRepository.closeQuestion") },
        closeAll: { try notExpected("VolumeHintsRepository.closeAll") },
        hintsStream: { .unexpected("VolumeHintsRepository.hintsStream") }
    )
}

extension SiriTipRepository {
    static let unexpected = SiriTipRepository(
        fetch: { try notExpected("SiriTipRepository.fetch") },
        close: { _ in try notExpected("SiriTipRepository.close") },
        markUsed: { try notExpected("SiriTipRepository.markUsed") },
        set: { _ in try notExpected("SiriTipRepository.set") },
        tipStream: { .unexpected("SiriTipRepository.tipStream") }
    )
}

private extension AsyncThrowingStream where Failure == Error {
    static func unexpected(_ call: String) -> Self {
        Issue.record("\(call) wasn't expected")
        return Self { $0.finish() }
    }
}
