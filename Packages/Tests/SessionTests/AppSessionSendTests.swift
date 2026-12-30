import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// The session's one way in (`AppSession.send(_:at:)`): what it stores is the transition's, the
/// situation it answers is the stored workout's, and a relaunch reads the same.
@Suite("Workout session, sent events")
struct AppSessionSendTests {
    private let container: ModelContainer

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    private static let start = Date(timeIntervalSinceReferenceDate: 1000)

    /// Push-ups, 1 set resting 20 s; then a plank, 1 × 30 s.
    private static func workout() throws -> Workout {
        var push = try WorkoutExercise(
            exercise: #require(Exercise.builtIn(id: "push-up")),
            weightUnit: .pounds,
        )
        push.plan.sets = 1
        push.setRest(20)
        var plank = try WorkoutExercise(
            exercise: #require(Exercise.builtIn(id: "plank")),
            weightUnit: .pounds,
        )
        plank.plan.sets = 1
        plank.plan.target = .time(seconds: 30)
        return Workout(name: "Core", exercises: [push, plank])
    }

    /// The six situations of a workout in progress, each reached by sends alone.
    enum Reached: CaseIterable {
        case comingUp
        case countingIn
        case doingReps
        case resting
        case doingTimed
        case allLogged
    }

    /// Sends to `reached` on `session`, started at `start`; the moment it is there.
    @discardableResult
    private static func drive(_ session: AppSession, to reached: Reached) throws -> Date {
        session.send(.start(session.current.id), at: start)
        guard reached != .comingUp else { return start.addingTimeInterval(0.3) }
        session.send(.startLanded, at: start)
        let clock = { (seconds: Double) throws -> Date in
            try #require(session.workoutSession).date(ofClock: seconds)
        }
        guard reached != .countingIn else { return start.addingTimeInterval(1) }
        guard reached != .doingReps else { return try clock(2) }
        let push = try #require(session.workoutSession.flatMap {
            LiveWorkout(workout: session.current, workoutSession: $0).currentSet
        })
        try session.send(.did(.log(push)), at: clock(10))
        guard reached != .resting else { return try clock(15) }
        // The rest over and noticed: the plank's "Start in", then its count.
        try session.send(.timePassed, at: clock(40))
        let plank = try #require(session.workoutSession?.count)
        guard reached != .doingTimed else { return try clock(plank.startClock + 5) }
        try session.send(.did(.log(plank.set)), at: clock(plank.startClock + 10))
        return try clock(plank.startClock + 20)
    }

    @Test(
        """
        Each situation, driven by sends, is the stored workout's, and a second store reads the \
        same
        """,
        arguments: Reached.allCases,
    )
    func situationIsStored(reached: Reached) async throws {
        let workout = try Self.workout()
        let session = AppSession(workout: workout, store: relaunch(), namer: .muscleGroupsOnly)
        session.save(workout)
        let now = try Self.drive(session, to: reached)
        let stored = try #require(session.workoutSession)
        let situation = session.situation(at: now)
        #expect(situation == LiveWorkout(workout: workout, workoutSession: stored)
            .situation(at: now))
        switch (reached, situation) {
        case (.comingUp, .comingUp), (.countingIn, .countingIn), (.doingReps, .doing(_, nil)),
             (.resting, .resting), (.doingTimed, .doing(_, .some)), (.allLogged, .allLogged):
            break
        default:
            Issue.record("\(reached) reads as \(situation)")
        }
        await session.writesLanded()
        let launch = try await relaunch().launch(weightUnit: .pounds)
        let reopened = try #require(launch.workoutSession)
        let shown = try #require(launch.workout)
        #expect(LiveWorkout(workout: shown, workoutSession: reopened)
            .situation(at: now) == situation)
    }

    @Test("""
    A finish sent as the Watch's action names the workout, sets its Health type, and is the one \
    Log has yet to bring in
    """)
    func finishSentAsAction() async throws {
        let workout = try Self.workout()
        let session = AppSession(workout: workout, store: relaunch(), namer: .muscleGroupsOnly)
        session.save(workout)
        await session.refreshLog()
        try Self.drive(session, to: .resting)
        let id = try #require(session.workoutSession?.id)
        session.receive(.finish, at: Self.start.addingTimeInterval(60))
        #expect(session.workoutSession == nil)
        #expect(session.justFinished == id)
        let finished = try #require(session.log?.workoutSessions.first { $0.id == id })
        #expect(finished.workoutName == "Core")
        #expect(finished.healthActivity != nil)
        await session.writesLanded()
        let stored = try await relaunch().finishedWorkoutSessions()
        #expect(stored.map(\.id) == [id])
        #expect(stored.first?.workoutName == "Core")
    }

    @Test("With no workout in progress, every event but Start stores nothing")
    func nothingWithoutWorkout() async throws {
        let workout = try Self.workout()
        let session = AppSession(workout: workout, store: relaunch(), namer: .muscleGroupsOnly)
        session.save(workout)
        let set = PlannedSet(row: workout.exercises[0].id, round: 1, side: nil)
        let events: [LiveWorkoutEvent] = [
            .arrived, .startLanded, .timePassed, .did(.log(set)), .did(.skipRest),
            .did(.extendRest(by: 15)), .did(.extendCount(by: 15)),
            .did(.beginCount(SetCount(set: set, startClock: 0))), .did(.pause), .did(.resume),
            .did(.finish), .did(.discard),
        ]
        var writes = 0
        session.onWorkoutChange.append { _ in writes += 1 }
        for event in events {
            session.send(event, at: Self.start)
        }
        #expect(writes == 0)
        #expect(session.workoutSession == nil)
        await session.writesLanded()
        #expect(try await relaunch().launch(weightUnit: .pounds).workoutSession == nil)
        #expect(try await relaunch().finishedWorkoutSessions().isEmpty)
    }

    @Test("A change to the set whose turn it is is stored, and the workout's end closes its sheet")
    func changeIsStoredAndEndClosesSheet() async throws {
        let workout = try Self.workout()
        let session = AppSession(workout: workout, store: relaunch(), namer: .muscleGroupsOnly)
        session.save(workout)
        let now = try Self.drive(session, to: .doingReps)
        let row = workout.exercises[0]
        let set = PlannedSet(row: row.id, round: 1, side: nil)
        var eight = row.plannedNumbers(round: 1)
        eight.target = .reps(8)
        let own = SetOwnNumbers(set: set, target: .reps(8))

        session.openRowSheet(RowSheet(id: row.id, set: SetOpening(set: set, part: .target)))
        #expect(session.rowSheet?.set?.set == set)
        session.change(set, to: eight, at: now)
        #expect(session.workoutSession?.ownNumbers == own)
        await session.writesLanded()
        #expect(try await relaunch().launch(weightUnit: .pounds).workoutSession?.ownNumbers == own)

        // The Watch ends the workout with the set's sheet still up: it has no set left to change.
        session.receive(.finish, at: now.addingTimeInterval(30))
        #expect(session.workoutSession == nil)
        #expect(session.rowSheet == nil)
    }
}
