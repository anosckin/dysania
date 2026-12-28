@testable import Dysania
import Foundation
import Synchronization
import Testing

/// Solving what it takes to end an alarm that has started ringing.
@MainActor
struct ProblemsViewModelTests {
    private let id = UUID()

    /// For an alarm of that severity. `markUp` is what happens after the last one.
    private func problems(
        _ severity: Severity = .mild,
        markUp: @escaping @Sendable (UUID) async throws(AlarmServiceError) -> Void = { _ in }
    ) async -> ProblemsViewModel {
        var alarms = AlarmRepository.unexpected
        alarms.fetch = { id in .sample(id: id, plan: .severity(severity), turnedOnAt: Calendar.dublin.at(3, 9, 22)) }
        var service = AlarmService.unexpected
        service.markUp = markUp
        let problems = ProblemsViewModel(alarmId: id, repository: alarms, service: service)
        await problems.setup()
        return problems
    }

    private func solve(_ problems: ProblemsViewModel) async throws -> Bool {
        problems.answer = try "\(#require(problems.problem).x)"
        return await problems.check()
    }

    // MARK: - Opening

    @Test(arguments: Severity.allCases)
    func thereAreAsManyAsTheSeverityAsks(severity: Severity) async {
        let problems = await problems(severity)
        #expect(problems.count == severity.problemCount)
        #expect(problems.number == 1)
        #expect(problems.problem != nil)
    }

    @Test func anAlarmThatCantBeReadSaysSo() async {
        var alarms = AlarmRepository.unexpected
        alarms.fetch = { _ in throw Broken() }
        let problems = ProblemsViewModel(alarmId: id, repository: alarms, service: .unexpected)
        await problems.setup()
        guard case let .error(error) = problems.viewState else { Issue.record("It opened"); return }
        #expect(error.title == "Couldn't Open This Alarm")
    }

    // MARK: - Solving

    @Test func theLastAnswerStopsTheRingsAndNoneBefore() async throws {
        let stopped = Mutex<[UUID]>([])
        let problems = await problems(.severe) { id in stopped.withLock { $0.append(id) } }
        for number in 1 ... 2 {
            #expect(problems.number == number)
            #expect(try await !solve(problems))
            #expect(stopped.withLock { $0.isEmpty })
        }
        #expect(problems.number == 3)
        #expect(try await solve(problems))
        #expect(stopped.withLock { $0 } == [id])
        #expect(problems.alertError == nil)
    }

    @Test func aWrongAnswerCountsForNothing() async throws {
        let problems = await problems(.moderate) { _ in Issue.record("The rings were stopped") }
        problems.answer = try "\(#require(problems.problem).x + 1)"
        #expect(await !problems.check())
        #expect(problems.isWrong)
        #expect(problems.number == 1)
        #expect(problems.answer.isEmpty)
        #expect(try await !solve(problems))
        #expect(!problems.isWrong)
        #expect(problems.number == 2)
    }

    /// Otherwise it could be guessed. Any one new problem can be the same by chance.
    @Test func aWrongAnswerGetsANewProblem() async throws {
        let problems = await problems()
        var seen: Set<LinearProblem> = []
        for _ in 0 ..< 50 {
            try seen.insert(#require(problems.problem))
            problems.answer = "0"
            _ = await problems.check()
        }
        #expect(seen.count > 1)
        #expect(problems.number == 1)
    }

    @Test(arguments: [("", false), (" ", false), ("x", false), ("7", true), ("12", true), ("٧", true)])
    func onlyANumberCanBeChecked(answer: String, canCheck: Bool) async {
        let problems = await problems { _ in Issue.record("The rings were stopped") }
        problems.answer = answer
        #expect(problems.canCheck == canCheck)
        guard !canCheck else { return }
        // Return on a keyboard does the same as the button.
        #expect(await !problems.check())
        #expect(!problems.isWrong)
        #expect(problems.answer == answer)
    }

    // MARK: - When the rings can't be stopped

    @Test func nothingHasToBeSolvedAgain() async throws {
        let isBroken = Mutex(true)
        let problems = await problems { _ async throws(AlarmServiceError) in
            if isBroken.withLock({ $0 }) { throw .notScheduled }
        }
        #expect(try await !solve(problems))
        #expect(problems.problem == nil)
        #expect(problems.alertError?.title == "Couldn't Stop the Other Rings")
        #expect(await !problems.stopRings())
        isBroken.withLock { $0 = false }
        #expect(await problems.stopRings())
    }

    // MARK: - The problems

    @Test func aProblemFitsInAClearHead() {
        for _ in 0 ..< 1000 {
            let problem = LinearProblem.random()
            #expect(problem.slope > 1 && problem.intercept > 0 && problem.x > 1)
            #expect(problem.y < 150)
        }
        #expect(LinearProblem(slope: 3, intercept: 7, x: 5).y == 22)
    }
}
