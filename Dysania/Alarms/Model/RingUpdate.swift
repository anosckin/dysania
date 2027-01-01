import Foundation

/// A config whose rings changed somewhere else: in an update of the app, or on another
/// device. The alarms here that use it ring the old way until someone picks.
struct RingUpdate: Hashable, Sendable {
    let plan: RingPlan
    let name: String
    /// What the config has now.
    let rings: [Int]
    /// What the alarms still have. `nil` when they don't all have the same.
    let formerRings: [Int]?
    let alarmCount: Int
}

extension RingUpdate {
    var title: String {
        String(localized: "\(name) Has Changed")
    }

    var message: String {
        guard let formerRings else {
            return String(localized: "It now rings \(Self.list(rings)) minutes before.")
        }
        return String(localized: "It now rings \(Self.list(rings)) minutes before. It was \(Self.list(formerRings)).")
    }

    var updateTitle: String {
        alarmCount == 1 ? String(localized: "Update the Alarm") : String(localized: "Update \(alarmCount) Alarms")
    }

    var keepTitle: String {
        alarmCount == 1 ? String(localized: "Keep Its Rings") : String(localized: "Keep Their Rings")
    }

    private static func list(_ rings: [Int]) -> String {
        rings.map { $0.formatted() }.formatted(.list(type: .and))
    }
}

extension [Alarm] {
    /// The ones that use the plan and don't have its rings.
    func behind(_ plan: RingPlan, rings: [Int]) -> [Alarm] {
        filter { $0.plan == plan && $0.rings != rings }
    }

    /// One for each config that alarms are behind on, built-in ones first.
    func ringUpdates(configs: [RingConfig]) -> [RingUpdate] {
        let sources = Severity.allCases.map { (plan: RingPlan.severity($0), name: $0.name, rings: $0.rings) }
            + configs.map { (plan: RingPlan.config(id: $0.id), name: $0.name, rings: $0.rings) }
        return sources.compactMap { source in
            let alarms = behind(source.plan, rings: source.rings)
            guard let first = alarms.first else { return nil }
            return RingUpdate(
                plan: source.plan,
                name: source.name,
                rings: source.rings,
                formerRings: alarms.allSatisfy { $0.rings == first.rings } ? first.rings : nil,
                alarmCount: alarms.count
            )
        }
    }
}
