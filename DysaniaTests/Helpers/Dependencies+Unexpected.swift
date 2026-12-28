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

private extension AsyncThrowingStream where Failure == Error {
    static func unexpected(_ call: String) -> Self {
        Issue.record("\(call) wasn't expected")
        return Self { $0.finish() }
    }
}
