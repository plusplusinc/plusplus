import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// An exercise removed on the phone while the wrist, out of reach, logs a set of it: the set is
/// kept under the exercise's name, once, and the Watch stops sending it.
extension LinkBothEndsTests {
    /// The phone logs the first set; then the link drops, the wrist logs the next, and the phone
    /// removes the exercise. The set the wrist logged.
    private func removeExerciseWristIsOn(_ link: PhoneLink) async throws -> LoggedSet {
        try logOnPhone()
        #expect(await eventually { agree() })
        wire.cut()
        #expect(await eventually { !link.isConnected })
        try watch.tap(.log(#require(watch.live?.currentSet)))
        #expect(await eventually { !watch.isPhoneInReach })
        var edited = session.current
        try edited.remove(#require(edited.exercises.first?.id))
        session.send(.edited(edited), at: .now)
        return try #require(watch.live?.workoutSession.sets.last)
    }

    @Test("A set of an exercise removed meanwhile comes to the workout still going, once")
    func setOfRemovedExerciseArrives() async throws {
        let link = try await start()
        // The workout screen shows, and has nothing to play for it.
        session.attach(ShownScreen(id: UUID()) { action, _ in
            Issue.record("Played \(action)")
        })
        let wrist = try await removeExerciseWristIsOn(link)
        wire.connect()
        #expect(await eventually { agree() })
        #expect(session.workoutSession?.sets.count == 2)
        #expect(session.workoutSession?.sets.last?.planned == wrist.planned)
        #expect(session.workoutSession?.sets.last?.loggedAt == wrist.loggedAt)
        _ = link
    }

    @Test("A set of an exercise removed before the phone's Finish is in Log under its name, once")
    func setOfRemovedExerciseInLog() async throws {
        let link = try await start()
        await session.refreshLog()
        let name = try #require(session.current.exercises.first?.exercise.name)
        let wrist = try await removeExerciseWristIsOn(link)
        session.finish(at: .now)
        wire.connect()
        #expect(await eventually { watch.linked == nil })
        await session.writesLanded()
        let stored = try #require(try await fixture.store().finishedWorkoutSessions().first)
        #expect(stored.sets.count == 2)
        #expect(stored.sets.last?.planned == wrist.planned)
        let logged = try #require(session.log?.workoutSessions.last)
        #expect(logged.sets.count == 2)
        let exercises = logged.loggedExercises(in: session.exercises)
        #expect(exercises.map(\.name) == [name])
        #expect(exercises.first?.rounds.count == 2)
        #expect(watch.ended?.sets == 2)
        _ = link
    }
}
