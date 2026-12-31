import CryptoKit
import Foundation

/// One ring as iOS should have it scheduled.
struct SystemRing: Identifiable, Hashable, Sendable {
    enum Schedule: Hashable, Sendable {
        /// The next time it's that time.
        case once(ClockTime)
        case weekly(ClockTime, Set<Weekday>)
        case on(Date)
    }

    /// How long after its time iOS may still ring an alarm. Minutes of delay
    /// have been reported, so this leaves plenty of room.
    static let latest: TimeInterval = 30 * 60

    let id: UUID
    let schedule: Schedule
    let title: String
    /// Its time has come. If iOS still has it, it may be about to ring, so it's
    /// left alone. If not, it already rang, and adding it would ring tomorrow.
    var isDue = false

    /// Brings back a repeating ring that's quiet today, on the same day next week.
    var isComeback: Bool {
        if case .on = schedule { true } else { false }
    }

    /// The same ring always gets the same id, so there's no list of ids to keep.
    /// The name is part of it: iOS shows it on the ring and can't rename one it has,
    /// so a new id makes `sync()` replace it. Without a name the id is what it was
    /// before alarms had names.
    static func id(alarmId: UUID, name: String, ring: Int) -> UUID {
        id(for: "\(alarmId.uuidString).\(ring)\(suffix(for: name))")
    }

    static func id(alarmId: UUID, name: String, comebackOf ring: Int) -> UUID {
        id(for: "\(alarmId.uuidString).\(ring).comeback\(suffix(for: name))")
    }

    private static func suffix(for name: String) -> String {
        name.isEmpty ? "" : ".named.\(name)"
    }

    private static func id(for name: String) -> UUID {
        let bytes = Array(SHA256.hash(data: Data(name.utf8)))
        return bytes.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
    }
}
