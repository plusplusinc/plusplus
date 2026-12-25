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

    @Test("Heard as the exercise jumped to counts, a set from the wrist leaves the count running")
    func lateLogWhileCounting() async throws {
        var two = workout
        let plank = try WorkoutExercise(
            exercise: #require(Exercise.builtIn(id: "plank")),
            weightUnit: .pounds,
        )
        two.exercises.append(plank)
        session.save(two)
        let link = try await start()
        wire.cut()
        session.jump(to: plank.id)
        session.landOnFirstSet()
        let count = try #require(session.workoutSession?.count)
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        #expect(await eventually { !watch.isPhoneInReach })

        wire.connect()
        #expect(await eventually { session.workoutSession?.sets.map(\.planned) == [first] })
        #expect(await eventually { agree() })
        for live in [session.live, watch.live] {
            #expect(live?.currentSet?.row == plank.id)
            #expect(live?.workoutSession.count == count)
            #expect(live?.rest() == nil)
        }
        _ = link
    }

    @Test("A log the phone sends right after a jump never logs the exercise left")
    func logAfterJump() async throws {
        let (link, last) = try await startOnTwo()
        try logOnPhone()
        // What the key names, drawn before the jump, as a tap or a count running out sends it.
        let left = try #require(session.live?.currentSet)
        let logged = session.workoutSession?.sets

        session.jump(to: last)
        session.log(left)
        #expect(session.workoutSession?.sets == logged)
        #expect(session.live?.currentSet?.row == last)

        let current = try #require(session.live?.currentSet)
        session.log(current)
        #expect(session.workoutSession?.sets.last?.planned == current)
        _ = link
    }

    @Test("A log the phone sends right after a set is taken back logs only that set, now current")
    func logAfterUnlog() async throws {
        let (link, _) = try await startOnTwo()
        try logOnPhone()
        let first = try #require(session.workoutSession?.sets.first?.planned)
        let second = try #require(session.live?.currentSet)

        session.unlog(first)
        session.log(second)
        #expect(session.workoutSession?.sets.isEmpty == true)
        session.log(first)
        #expect(session.workoutSession?.sets.map(\.planned) == [first])
        _ = link
    }
}
