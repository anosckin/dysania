@testable import Dysania
import Foundation
import Testing

/// Each hint is shown once, and never both at the same time.
@Suite(.timeLimit(.minutes(1)))
struct VolumeHintsRepositoryTests {
    private let local: LocalDataSource
    private let hints: VolumeHintsRepository

    init() {
        local = LocalDataSource(stack: CoreDataStack(inMemory: true))
        hints = .live(local: local)
    }

    private func start(_ tip: VolumeHints.Progress, _ question: VolumeHints.Progress) async throws {
        try await local.updateSingleton(VolumeHints.self) { $0 = VolumeHints(tip: tip, question: question) }
    }

    private func now() async throws -> VolumeHints? {
        var stream = await hints.hintsStream().makeAsyncIterator()
        return try await stream.next()
    }

    @Test func bothWaitAtFirst() async throws {
        #expect(try await now() == VolumeHints(tip: .waiting, question: .waiting))
    }

    @Test(arguments: [(.waiting, .showing), (.showing, .showing), (.done, .done)] as [(VolumeHints.Progress, VolumeHints.Progress)])
    func theTipIsShownOnce(before: VolumeHints.Progress, after: VolumeHints.Progress) async throws {
        try await start(before, .waiting)
        try await hints.showTip()
        #expect(try await now() == VolumeHints(tip: after, question: .waiting))
    }

    @Test(arguments: [.waiting, .showing, .done] as [VolumeHints.Progress])
    func aClosedTipDoesntComeBack(before: VolumeHints.Progress) async throws {
        try await start(before, .waiting)
        try await hints.closeTip()
        try await hints.showTip()
        #expect(try await now() == VolumeHints(tip: .done, question: .waiting))
    }

    @Test(arguments: [.waiting, .showing, .done] as [VolumeHints.Progress])
    func theQuestionTakesTheTipsPlace(tip: VolumeHints.Progress) async throws {
        try await start(tip, .waiting)
        try await hints.ask()
        #expect(try await now() == VolumeHints(tip: .done, question: .showing))
        try await hints.showTip()
        #expect(try await now()?.tip == .done)
    }

    @Test func theQuestionIsAskedOnce() async throws {
        try await hints.ask()
        try await hints.closeQuestion()
        try await hints.ask()
        #expect(try await now() == VolumeHints(tip: .done, question: .done))
    }

    @Test func leavingTheAppClosesOnlyWhatWasSeen() async throws {
        try await hints.closeAll()
        #expect(try await now() == VolumeHints(tip: .waiting, question: .waiting))
        try await start(.showing, .waiting)
        try await hints.closeAll()
        #expect(try await now() == VolumeHints(tip: .done, question: .waiting))
        try await start(.done, .showing)
        try await hints.closeAll()
        #expect(try await now() == VolumeHints(tip: .done, question: .done))
    }

    @Test func theStreamFollowsEveryStep() async throws {
        var stream = await hints.hintsStream().makeAsyncIterator()
        #expect(try await stream.next()?.tip == .waiting)
        try await hints.showTip()
        #expect(try await stream.next()?.tip == .showing)
        try await hints.closeTip()
        #expect(try await stream.next()?.tip == .done)
    }

    /// They're in people's databases.
    @Test func theSavedNamesStayTheSame() {
        #expect([VolumeHints.Progress.waiting, .showing, .done].map(\.rawValue) == ["waiting", "showing", "done"])
    }
}
