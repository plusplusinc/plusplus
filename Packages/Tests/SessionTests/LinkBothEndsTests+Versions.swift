import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// A phone and a Watch apart by the build that let a plan's sets differ, as between the two
/// installs of an update.
extension LinkBothEndsTests {
    @Test("""
    A Watch build without sets' own numbers shows the one number, and every set it logs is in \
    the finished workout, planned and done at its own
    """)
    func watchBehind() async throws {
        let numbers = [(12, 30.0), (10, 35), (8, 40)].map { reps, pounds in
            SetNumbers(target: .reps(reps), weight: Weight(pounds, .pounds))
        }
        session.current.exercises[0].plan.sets = 3
        session.current.exercises[0].plan.repsBySet = .init(isVariable: true, values: [12, 10, 8])
        session.current.exercises[0].plan.weightBySet = .init(
            isVariable: true,
            values: [30, 35, 40],
        )
        wire.watchIsBehind.withLock { $0 = true }
        let link = try await start()
        let plan = session.current.exercises[0].plan
        let one = SetNumbers(target: plan.target, weight: plan.weight)

        for round in 1 ... 3 {
            let set = try #require(watch.live?.currentSet)
            #expect(set.round == round)
            #expect(watch.live?.numbers(of: set) == one)
            watch.tap(.log(set))
            #expect(await eventually { session.workoutSession?.sets.count == round })
            #expect(await eventually { agree() })
            watch.tap(.skipRest)
        }
        await session.refreshLog()
        session.finish(at: .now)
        await session.writesLanded()

        let finished = try #require(try await fixture.store().finishedWorkoutSessions().first)
        #expect(finished.sets.map(\.plannedNumbers) == numbers)
        #expect(finished.sets.map(\.numbers) == numbers)
        _ = link
    }
}
