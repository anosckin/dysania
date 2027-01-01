import AppIntents
import Foundation

/// "Wake me up at 7 with Dysania." Siri understands the sentence and fills these in.
/// The rings are the ones new alarms start with.
@AppIntent(schema: .clock.createAlarm)
struct CreateAlarmIntent {
    var time: DateComponents
    var label: String?
    var recurrenceDays: Calendar.RecurrenceRule?
    /// Siri always sends it. Dysania has no snooze, so it changes nothing.
    var canSnooze: Bool

    func perform() async throws -> some ReturnsValue<AlarmEntity> & ProvidesDialog {
        let clock = TimeClient.live()
        let service = DependencyContainer.shared.alarms

        let request: AlarmRequest
        do throws(AlarmRequestError) {
            request = try AlarmRequest(
                time: time, label: label, recurrence: recurrenceDays, now: clock.now(), calendar: clock.calendar()
            )
        } catch {
            throw SiriAlarmError(error)
        }

        // An alarm that can't ring isn't worth having.
        let isAllowed: Bool
        do {
            isAllowed = try await service.requestPermission()
        } catch {
            // iOS couldn't ask from here. The way out is the same as after a no.
            isAllowed = false
        }
        guard isAllowed else { throw SiriAlarmError.notAllowed }

        do throws(AlarmServiceError) {
            let alarm = try await service.addAlarm(request.upBy, request.name, request.weekdays)
            // The rings start before the time that was asked for, so Siri says when.
            return .result(
                value: AlarmEntity(alarm, now: clock.now(), calendar: clock.calendar()),
                dialog: "\(alarm.ringsText)"
            )
        } catch {
            throw SiriAlarmError(error, upBy: request.upBy)
        }
    }
}

/// What Siri says when it didn't work: what failed, and what to do about it.
enum SiriAlarmError: Error, Equatable, CustomLocalizedStringResourceConvertible {
    case noTime
    case repeatsAnotherWay
    case notTheNextTime(ClockTime)
    case notAllowed
    case notSaved
    case tooManyRings(ClockTime)
    case notScheduled(ClockTime)

    init(_ error: AlarmRequestError) {
        self = switch error {
        case .noTime: .noTime
        case .repeatsAnotherWay: .repeatsAnotherWay
        case let .notTheNextTime(upBy): .notTheNextTime(upBy)
        }
    }

    init(_ error: AlarmServiceError, upBy: ClockTime) {
        self = switch error {
        // A new alarm can't be part of the way through its rings.
        case .notSaved, .active: .notSaved
        case .tooManyRings: .tooManyRings(upBy)
        case .notScheduled: .notScheduled(upBy)
        }
    }

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noTime:
            "Dysania needs a time to be up by. Try again with one."
        case .repeatsAnotherWay:
            "Dysania only repeats on days of the week. Try again with those."
        case let .notTheNextTime(upBy):
            "Dysania can only set it for the next time it's \(upBy.text), or for days of the week."
        case .notAllowed:
            "Dysania isn't allowed to ring. Allow alarms for Dysania in the Settings app, then try again."
        case .notSaved:
            "Dysania couldn't add it, so it won't ring. Try again."
        case let .tooManyRings(upBy):
            "\(upBy.text) is saved, but iOS won't take any more alarms. Open Dysania and turn off another alarm."
        case let .notScheduled(upBy):
            "\(upBy.text) is saved, but it may not ring. Open Dysania and save it again."
        }
    }
}
