@testable import Dysania
import Foundation
import Synchronization

/// A clock that only moves when a test moves it.
final class TestClock: Sendable {
    let calendar: Calendar
    private let date: Mutex<Date>

    init(_ date: Date, calendar: Calendar = .dublin) {
        self.calendar = calendar
        self.date = Mutex(date)
    }

    var now: Date {
        date.withLock { $0 }
    }

    func move(to date: Date) {
        self.date.withLock { $0 = date }
    }

    var client: TimeClient {
        TimeClient(now: { self.now }, calendar: { self.calendar })
    }
}
