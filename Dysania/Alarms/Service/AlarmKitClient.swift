import AlarmKit
import Foundation
import SwiftUI

/// The copy of the rings that iOS keeps. It only passes things on. What should
/// ring is up to `AlarmService`.
struct AlarmKitClient: Sendable {
    var authorizationState: @Sendable () -> AlarmManager.AuthorizationState
    /// iOS only asks the first time. After that this returns the earlier answer.
    var requestAuthorization: @Sendable () async throws -> AlarmManager.AuthorizationState

    /// Everything iOS has from this app, also what's ringing now.
    var rings: @Sendable () throws -> [ScheduledRing]
    /// Throws `AlarmManager.AlarmError.maximumLimitReached` when iOS has no room for it.
    var schedule: @Sendable (_ ring: SystemRing) async throws -> Void
    var cancel: @Sendable (_ id: UUID) throws -> Void
    /// Ends a ring that's going off now.
    var stop: @Sendable (_ id: UUID) throws -> Void
}

extension AlarmKitClient {
    static func live() -> Self {
        Self(
            authorizationState: {
                AlarmManager.shared.authorizationState
            },
            requestAuthorization: {
                try await AlarmManager.shared.requestAuthorization()
            },
            rings: {
                try AlarmManager.shared.alarms.map(ScheduledRing.init)
            },
            schedule: { ring in
                _ = try await AlarmManager.shared.schedule(id: ring.id, configuration: configuration(for: ring))
            },
            cancel: { id in
                try AlarmManager.shared.cancel(id: id)
            },
            stop: { id in
                try AlarmManager.shared.stop(id: id)
            }
        )
    }

    /// As plain numbers. iOS draws the alert, and there `.accentColor` is blue.
    private static let tint = Color(Color(.accent).resolve(in: EnvironmentValues()))

    private static func configuration(for ring: SystemRing) -> AlarmManager.AlarmConfiguration<RingMetadata> {
        let alert = AlarmPresentation.Alert(
            title: "\(ring.title)",
            secondaryButton: AlarmButton(text: "I'm Up", textColor: .white, systemImageName: "sun.max.fill"),
            secondaryButtonBehavior: .custom
        )
        return .alarm(
            schedule: ring.schedule.systemSchedule,
            attributes: AlarmAttributes(presentation: AlarmPresentation(alert: alert), tintColor: tint),
            stopIntent: RingStoppedIntent(),
            secondaryIntent: OpenWakeUpIntent()
        )
    }
}

/// AlarmKit wants a type here even when there's nothing to add.
private struct RingMetadata: AlarmMetadata {}

private extension ScheduledRing {
    init(_ alarm: AlarmKit.Alarm) {
        self.init(
            id: alarm.id,
            schedule: alarm.schedule.flatMap(SystemRing.Schedule.init),
            isRinging: alarm.state == .alerting
        )
    }
}

private extension SystemRing.Schedule {
    init?(_ schedule: AlarmKit.Alarm.Schedule) {
        switch schedule {
        case let .fixed(date):
            self = .on(date)
        case let .relative(relative):
            let time = ClockTime(hour: relative.time.hour, minute: relative.time.minute)
            switch relative.repeats {
            case .never:
                self = .once(time)
            case let .weekly(systemDays):
                // A set, because iOS may hand the days back in another order.
                self = .weekly(time, Set(Weekday.allCases.filter { systemDays.contains($0.systemDay) }))
            @unknown default:
                return nil
            }
        @unknown default:
            return nil
        }
    }

    var systemSchedule: AlarmKit.Alarm.Schedule {
        switch self {
        case let .once(time):
            .relative(.init(time: time.systemTime))
        case let .weekly(time, days):
            .relative(.init(time: time.systemTime, repeats: .weekly(days.map(\.systemDay))))
        case let .on(date):
            .fixed(date)
        }
    }
}

private extension ClockTime {
    var systemTime: AlarmKit.Alarm.Schedule.Relative.Time {
        .init(hour: hour, minute: minute)
    }
}

private extension Weekday {
    var systemDay: Locale.Weekday {
        switch self {
        case .sunday: .sunday
        case .monday: .monday
        case .tuesday: .tuesday
        case .wednesday: .wednesday
        case .thursday: .thursday
        case .friday: .friday
        case .saturday: .saturday
        }
    }
}
