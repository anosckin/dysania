import Foundation

/// What time it is, and the calendar and time zone to read it in. Both are looked
/// up again on every use, because the user can travel or change their settings
/// while the app is open.
struct TimeClient: Sendable {
    var now: @Sendable () -> Date
    var calendar: @Sendable () -> Calendar
}

extension TimeClient {
    static func live() -> Self {
        Self(
            now: { .now },
            calendar: { .current }
        )
    }
}
