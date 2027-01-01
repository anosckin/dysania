@testable import Dysania
import Foundation
import Testing

/// When the tip about Siri shows. It's 5:00 on 10 March in Dublin.
struct SiriTipTests {
    private let calendar = Calendar.dublin
    private let now = Calendar.dublin.at(3, 10, 5)
    private let tips = SiriTipRepository.live(local: LocalDataSource(stack: CoreDataStack(inMemory: true)))

    private func stored() async throws -> SiriTip? {
        var stream = await tips.tipStream().makeAsyncIterator()
        return try await stream.next()
    }

    @Test func itShowsUntilItIsClosed() async throws {
        #expect(try await stored() == SiriTip(closedAt: nil, wasUsed: false))
        #expect(SiriTip.defaultValue.isShowing(at: now))
    }

    @Test func closedItStaysAwayForAWeekAndNoLonger() {
        let tip = SiriTip(closedAt: now, wasUsed: false)
        #expect(!tip.isShowing(at: now))
        #expect(!tip.isShowing(at: calendar.at(3, 16, 5)))
        #expect(!tip.isShowing(at: calendar.at(3, 17, 5)))
        #expect(tip.isShowing(at: calendar.at(3, 17, 5, 0, 1)))
    }

    /// Each closing starts the week again.
    @Test func closingItAgainIsRemembered() async throws {
        try await tips.close(now)
        try await tips.close(calendar.at(3, 20, 5))
        #expect(try await stored() == SiriTip(closedAt: calendar.at(3, 20, 5), wasUsed: false))
    }

    @Test func onceUsedItNeverShows() async throws {
        try await tips.close(now)
        try await tips.markUsed()
        let tip = try #require(try await stored())
        #expect(tip == SiriTip(closedAt: now, wasUsed: true))
        #expect(!tip.isShowing(at: calendar.at(12, 1, 5)))
        #expect(!SiriTip(closedAt: nil, wasUsed: true).isShowing(at: now))
        // Closing it afterwards changes nothing about that.
        try await tips.close(calendar.at(3, 20, 5))
        #expect(try await stored()?.wasUsed == true)
    }
}
