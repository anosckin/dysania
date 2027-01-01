@testable import Dysania
import Foundation
import Testing

/// Setting what the app remembers about the Siri tip. It's 5:00 on 10 March in Dublin.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct DebugViewModelTests {
    private let calendar = Calendar.dublin
    private let app = TestApp(at: Calendar.dublin.at(3, 10, 5))

    private func debug(siriTip: SiriTipRepository? = nil) -> DebugViewModel {
        DebugViewModel(siriTipRepository: siriTip ?? app.siriTip, time: app.clock.client)
    }

    private func opened() async -> DebugViewModel {
        let debug = debug()
        await debug.setup()
        return debug
    }

    @Test func itOpensOnWhatIsStored() async throws {
        try await app.siriTip.close(calendar.at(3, 9, 5))
        let debug = await opened()
        #expect(debug.siriTip == SiriTip(closedAt: calendar.at(3, 9, 5), wasUsed: false))
        #expect(!debug.isSiriTipShowing)
    }

    @Test func aClosedTipCanBeBroughtBack() async throws {
        try await app.siriTip.close(app.clock.client.now())
        let debug = await opened()
        await debug.neverClosed()
        try await eventually("the tip back") { debug.isSiriTipShowing }
        #expect(try await app.siriTip.fetch() == SiriTip(closedAt: nil, wasUsed: false))
    }

    @Test func itCanBeClosedNowOrOverAWeekAgo() async throws {
        let debug = await opened()
        await debug.closedJustNow()
        try await eventually("the tip gone") { !debug.isSiriTipShowing }
        #expect(debug.siriTip.closedAt == calendar.at(3, 10, 5))
        await debug.closedOverAWeekAgo()
        try await eventually("the tip back") { debug.isSiriTipShowing }
        #expect(debug.siriTip.closedAt == calendar.at(3, 3, 4, 59))
    }

    @Test func usedCanBeSetAndTakenBack() async throws {
        let debug = await opened()
        await debug.setUsed(true)
        try await eventually("it used") { debug.siriTip.wasUsed && !debug.isSiriTipShowing }
        await debug.setUsed(false)
        try await eventually("it not used") { debug.isSiriTipShowing }
        #expect(debug.alertError == nil)
    }

    @Test func aChangeThatFailsSaysSo() async throws {
        var tips = app.siriTip
        tips.set = { _ in throw Broken() }
        let debug = debug(siriTip: tips)
        await debug.setup()
        await debug.neverClosed()
        #expect(debug.alertError?.title == "Couldn't Change the Siri Tip")
    }

    @Test func itSaysWhenItCantLoad() async {
        var tips = SiriTipRepository.unexpected
        tips.fetch = { throw Broken() }
        let debug = debug(siriTip: tips)
        await debug.setup()
        guard case let .error(error) = debug.viewState else {
            Issue.record("It should have failed to load")
            return
        }
        #expect(error.title == "Couldn't Load the Debug Values")
    }
}
