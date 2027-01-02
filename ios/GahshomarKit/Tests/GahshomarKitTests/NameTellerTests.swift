import Foundation
import Testing
@testable import GahshomarKit

/// The requests to iOS to read the events' names again (NameTeller), on a clock of the test's own.
struct NameTellerTests {
    private final class Clock: @unchecked Sendable {
        var time: TimeInterval = 1000
        var requests: [TimeInterval] = []
        private var plans: [(at: TimeInterval, run: @Sendable () -> Void)] = []
        private(set) var teller: NameTeller!

        init() {
            teller = NameTeller(now: { [unowned self] in time },
                                later: { [unowned self] wait, run in plans.append((time + wait, run)) },
                                ask: { [unowned self] in requests.append(time - 1000) })
        }

        /// Lets time pass, and what was planned happen at its time.
        func run(to end: TimeInterval) {
            while let next = plans.indices.filter({ plans[$0].at <= 1000 + end }).min(by: { plans[$0].at < plans[$1].at }) {
                let plan = plans.remove(at: next)
                time = max(time, plan.at)
                plan.run()
            }
            time = 1000 + end
        }
    }

    /// Opened, an event saved, the event deleted, as in testAddEditDeleteEvent of run 53325556152, where iOS answered nothing.
    @Test func unansweredRequestsDoNotPileUp() {
        let c = Clock()
        for second in [0.0, 21, 29] {
            c.run(to: second)
            c.teller.tell()
        }
        c.run(to: 29.5)
        #expect(c.requests == [0])
        // Both changes are told once, at the end of the 30 seconds.
        c.run(to: 300)
        #expect(c.requests == [0, 30])
    }

    @Test func eachChangeIsToldAtOnceWhenTheSystemAnswers() {
        let c = Clock()
        for second in [0.0, 21, 29] {
            c.run(to: second)
            c.teller.tell()
            c.run(to: second + 0.1)
            c.teller.answered()
        }
        c.run(to: 300)
        #expect(c.requests == [0, 21, 29])
    }

    /// The late answer has the newest names: nothing is left to tell, and the next change is told at once.
    @Test func aLateAnswerSettlesTheChangesBeforeIt() {
        let c = Clock()
        c.teller.tell()
        c.run(to: 5)
        c.teller.tell()
        c.run(to: 10)
        c.teller.answered()
        c.run(to: 12)
        c.teller.tell()
        c.run(to: 20)
        c.teller.tell()
        c.run(to: 41)
        #expect(c.requests == [0, 12])
        c.run(to: 300)
        #expect(c.requests == [0, 12, 42])
    }

    @Test func withoutAnyAnswerTheRequestsGetRarer() {
        let c = Clock()
        for second in 0...1300 {
            c.run(to: Double(second))
            c.teller.tell()
        }
        c.run(to: 1300)
        #expect(c.requests == [0, 30, 630, 1230])
    }
}
