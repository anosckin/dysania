import CoreData
import Foundation

extension Alarm: PersistableModel {
    static let entityName = "CDAlarm"

    static func attributeName(for field: Field) -> String {
        switch field {
        case .upBy: #keyPath(CDAlarm.upByMinutes)
        case .configId: #keyPath(CDAlarm.configId)
        }
    }

    static func map(_ cd: CDAlarm) -> Alarm {
        Alarm(
            id: cd.id,
            name: cd.name,
            upBy: ClockTime(minutesAfterMidnight: Int(cd.upByMinutes)),
            weekdays: Set(Weekday.allCases.filter { cd.weekdays & $0.bit != 0 }),
            plan: plan(of: cd),
            rings: cd.rings,
            turnedOnAt: cd.turnedOnAt,
            quietUntil: cd.quietUntil
        )
    }

    static func apply(_ alarm: Alarm, to cd: CDAlarm) {
        cd.id = alarm.id
        cd.name = alarm.name
        cd.upByMinutes = Int32(alarm.upBy.minutesAfterMidnight)
        cd.weekdays = alarm.weekdays.reduce(0) { $0 | $1.bit }
        cd.rings = alarm.rings
        cd.turnedOnAt = alarm.turnedOnAt
        cd.quietUntil = alarm.quietUntil
        switch alarm.plan {
        case let .severity(severity):
            cd.severity = severity.rawValue
            cd.configId = nil
        case let .config(id):
            cd.severity = nil
            cd.configId = id
        case .custom:
            cd.severity = nil
            cd.configId = nil
        }
    }

    private static func plan(of cd: CDAlarm) -> RingPlan {
        if let id = cd.configId { return .config(id: id) }
        if let severity = cd.severity.flatMap(Severity.init) { return .severity(severity) }
        return .custom
    }
}

private extension Weekday {
    var bit: Int32 {
        1 << Int32(rawValue)
    }
}
