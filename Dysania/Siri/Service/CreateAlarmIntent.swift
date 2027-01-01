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
        let (entity, answer) = try await SiriAlarm.add(time: time, label: label, recurrence: recurrenceDays)
        return .result(value: entity, dialog: "\(answer)")
    }
}

/// The way in that always works: "Dysania alarm", and Siri asks for the time. Siri only
/// hands over a whole sentence when it catches the app's name, and it doesn't always.
struct AddAlarmIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Alarm"

    @Parameter(title: "Be up by", kind: .time, requestValueDialog: "What time do you have to be up by?")
    var time: Date

    func perform() async throws -> some ReturnsValue<AlarmEntity> & ProvidesDialog {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        let (entity, answer) = try await SiriAlarm.add(time: parts, label: nil, recurrence: nil)
        return .result(value: entity, dialog: "\(answer)")
    }
}

struct DysaniaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddAlarmIntent(),
            phrases: [
                "\(.applicationName) alarm",
                "New \(.applicationName) alarm",
                "Set a \(.applicationName) alarm",
                "Wake me up with \(.applicationName)"
            ],
            shortTitle: "Add Alarm",
            systemImageName: "alarm"
        )
    }
}

/// What both ways in do.
enum SiriAlarm {
    /// What to say to Siri. Never translated: it only knows the phrase in English.
    static let phrase = "Dysania alarm"

    /// What Siri says back. The rings start before the time that was asked for, so it says when.
    static func answer(for alarm: Alarm) -> String {
        "\(String(localized: "Up by \(alarm.upBy.text)")). \(alarm.ringsText)."
    }

    /// The alarm, and what Siri says back: its time, and when the rings start.
    static func add(
        time: DateComponents,
        label: String?,
        recurrence: Calendar.RecurrenceRule?,
        service: AlarmService = DependencyContainer.shared.alarms,
        tips: SiriTipRepository = .live(),
        clock: TimeClient = .live()
    ) async throws(SiriAlarmError) -> (AlarmEntity, String) {

        let request: AlarmRequest
        do throws(AlarmRequestError) {
            request = try AlarmRequest(
                time: time, label: label, recurrence: recurrence, now: clock.now(), calendar: clock.calendar()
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
            do {
                try await tips.markUsed()
            } catch {
                // Quiet on purpose: the alarm is added. The tip about Siri just shows once more.
            }
            return (AlarmEntity(alarm, now: clock.now(), calendar: clock.calendar()), answer(for: alarm))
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
