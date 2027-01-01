import AppIntents
import Foundation

/// An alarm the way Siri knows one. Apple decides which properties it has.
@AppEntity(schema: .clock.alarm)
struct AlarmEntity {
    static let defaultQuery = AlarmEntityQuery()

    let id: UUID

    var time: DateComponents
    var isEnabled: Bool
    var label: String?
    var recurrenceDays: Calendar.RecurrenceRule?
    /// Dysania has no snooze.
    var canSnooze: Bool
    var triggerState: AlarmTriggerState

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(ClockTime(hour: time.hour ?? 0, minute: time.minute ?? 0).text)",
            subtitle: label.map { "\($0)" }
        )
    }

    init(_ alarm: Alarm, now: Date, calendar: Calendar) {
        id = alarm.id
        time = DateComponents(hour: alarm.upBy.hour, minute: alarm.upBy.minute)
        isEnabled = alarm.turnedOnAt != nil
        label = alarm.name.isEmpty ? nil : alarm.name
        recurrenceDays = alarm.weekdays.isEmpty ? nil : .weekly(
            calendar: calendar,
            weekdays: Weekday.inCalendarOrder(of: calendar).filter(alarm.weekdays.contains).map { .every($0.localeWeekday) }
        )
        canSnooze = false
        triggerState = alarm.isActive(at: now, calendar: calendar) ? .firing : .none
    }
}

@AppEnum(schema: .clock.alarmTriggerState)
enum AlarmTriggerState: String {
    case firing
    case snoozed
    case none

    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .firing: "Ringing",
        .snoozed: "Snoozed",
        .none: "Not Ringing"
    ]
}

struct AlarmEntityQuery: EntityQuery {
    func entities(for identifiers: [AlarmEntity.ID]) async throws -> [AlarmEntity] {
        let time = TimeClient.live()
        return try await AlarmRepository.live().fetchAll()
            .filter { identifiers.contains($0.id) }
            .map { AlarmEntity($0, now: time.now(), calendar: time.calendar()) }
    }
}
