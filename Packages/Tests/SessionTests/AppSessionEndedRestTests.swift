import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// A rest over, kept over by an edit (`LiveWorkout.keepingRestOver(for:at:)`), through the
/// session and its store: the edit's send stores the workout session with the plan, and a
/// relaunch, a second store over the same container, opens on the set.
@Suite("Workout session, an ended rest")
struct AppSessionEndedRestTests {
    private let container: ModelContainer

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    private static let start = Date(timeIntervalSinceReferenceDate: 1000)

    @Test("""
    A rest raised once it has ended, sent as the screen's edit, leaves the set up, and a \
    relaunch reads the longer rest and opens on the set, with a real skip left as tapped
    """)
    func relaunchOpensOnTheSet() async throws {
        var push = try WorkoutExercise(
            exercise: #require(Exercise.builtIn(id: "push-up")),
            weightUnit: .pounds,
        )
        push.plan.sets = 3
        push.setRest(30)
        let workout = Workout(name: "Push", exercises: [push])
        let session = AppSession(workout: workout, store: relaunch(), namer: .muscleGroupsOnly)
        session.save(workout)
        session.send(.start(workout.id), at: Self.start)
        session.send(.startLanded, at: Self.start)
        let clock = { (seconds: Double) throws -> Date in
            try #require(session.workoutSession).date(ofClock: seconds)
        }
        let first = PlannedSet(row: push.id, round: 1, side: nil)
        let second = PlannedSet(row: push.id, round: 2, side: nil)
        try session.send(.did(.log(first)), at: clock(10))
        // The rest ran out at 0:40 and left at 0:41; at 0:50 the set is up.
        #expect(try session.situation(at: clock(50)) == .doing(second, nil))
        var raised = workout
        raised.exercises[0].setRest(120)
        try session.send(.edited(raised), at: clock(50))
        for later in [50.0, 51, 129, 131] {
            #expect(try session.situation(at: clock(later)) == .doing(second, nil), "\(later)")
        }

        await session.writesLanded()
        let launch = try await relaunch().launch(weightUnit: .pounds)
        let reopened = try #require(launch.workoutSession)
        let shown = try #require(launch.workout)
        #expect(shown.exercises.first?.rest == 120, "The edit is stored")
        let live = LiveWorkout(workout: shown, workoutSession: reopened)
        for later in [50.0, 51, 129, 131] {
            #expect(try live.situation(at: clock(later)) == .doing(second, nil), "\(later)")
            #expect(try LiveWorkoutPhase(resuming: live, at: clock(later)).resting == nil)
        }

        // The next set's rest, skipped by a tap, keeps the tap's clock through a later edit.
        try session.send(.did(.log(second)), at: clock(60))
        try session.send(.did(.skipRest), at: clock(70))
        var longer = raised
        longer.exercises[0].setRest(180)
        try session.send(.edited(longer), at: clock(90))
        #expect(session.workoutSession?.sets.last?.restSkippedAt == 70)
        let third = PlannedSet(row: push.id, round: 3, side: nil)
        #expect(try session.situation(at: clock(91)) == .doing(third, nil))
    }
}
