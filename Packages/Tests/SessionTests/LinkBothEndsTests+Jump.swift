import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// A jump and a set taken back on the phone, as the Watch follows them.
extension LinkBothEndsTests {
    /// Start, with pull-ups after the bench press.
    private func startOnTwo() async throws -> (link: PhoneLink, last: WorkoutExercise.ID) {
        var two = workout
        let pullUp = try WorkoutExercise(
            exercise: #require(Exercise.builtIn(id: "pull-up")),
            weightUnit: .pounds,
        )
        two.exercises.append(pullUp)
        session.save(two)
        return try await (start(), pullUp.id)
    }

    @Test("A jump on the phone moves the Watch, and a set it takes back goes there too")
    func jumpAndUnlog() async throws {
        let (link, last) = try await startOnTwo()
        try logOnPhone()
        let first = try #require(session.workoutSession?.sets.first?.planned)

        session.jump(to: last)
        #expect(session.workoutSession?.jump?.row == last)
        #expect(await eventually { watch.live?.currentSet?.row == last })
        #expect(await eventually { agree() })

        session.unlog(first)
        #expect(session.workoutSession?.sets.isEmpty == true)
        #expect(await eventually { watch.live?.workoutSession.sets.isEmpty == true })
        #expect(await eventually { agree() })
        _ = link
    }

    @Test("A set logged on the wrist out of reach is kept after a jump on the phone, which stands")
    func jumpWhileOutOfReach() async throws {
        let (link, last) = try await startOnTwo()
        wire.cut()
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        #expect(await eventually { !watch.isPhoneInReach })
        session.jump(to: last)

        wire.connect()
        #expect(await eventually { session.workoutSession?.sets.map(\.planned) == [first] })
        #expect(session.workoutSession?.jump?.row == last)
        #expect(await eventually { agree() })
        #expect(watch.live?.currentSet?.row == last)
        _ = link
    }
}
