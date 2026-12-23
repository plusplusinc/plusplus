import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// A set's own numbers across the two devices: stepped on the phone before its log, read on the
/// wrist, and logged from there.
extension LinkBothEndsTests {
    @Test("A set stepped on the phone reads so on the wrist, and a log there logs it at that")
    func steppedOnPhoneLoggedOnWrist() async throws {
        let link = try await start()
        let first = try #require(watch.live?.currentSet)
        let plan = try #require(watch.live?.numbers(of: first))
        var own = plan
        own.target = .reps(3)

        session.change(first, to: own, at: .now)
        #expect(session.workoutSession?.ownNumbers == SetOwnNumbers(set: first, target: .reps(3)))
        #expect(await eventually { watch.live?.numbers(of: first) == own })

        watch.tap(.log(first))
        #expect(await eventually { session.workoutSession?.sets.count == 1 })
        let logged = try #require(session.workoutSession?.sets.first)
        #expect(logged.numbers == own)
        #expect(logged.plannedNumbers == plan)
        #expect(session.workoutSession?.ownNumbers == nil)
        #expect(session.current.exercises.first?.plannedNumbers(round: 1) == plan)
        #expect(await eventually { agree() })
        _ = link
    }
}
