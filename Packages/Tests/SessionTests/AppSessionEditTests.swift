import Foundation
import Observation
import SwiftData
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// The workout screen's edits to the open workout, as the session stores them. Saves are counted
/// as the store's history transactions; one held while a ruler moves is
/// `AppSessionHeldSaveTests`', and the order of edits and switches `AppSessionTests`'.
@Suite("Workout session, edits")
struct AppSessionEditTests: StoreFixture {
    let container: ModelContainer
    /// Two rows in a superset, then a plain one.
    private let workout: Workout

    init() throws {
        container = try .inMemory()
        let rows = try ["barbell-bench-press", "push-up", "plank"].map { id in
            try WorkoutExercise(
                exercise: #require(Exercise.builtIn(id: id)),
                weightUnit: .pounds,
            )
        }
        var workout = Workout(name: "Upper", exercises: rows)
        workout.join(rows[0].id, .below)
        self.workout = workout
    }

    /// How many saves have landed in the store.
    private func saves() throws -> Int {
        try ModelContext(container)
            .fetchHistory(HistoryDescriptor<DefaultHistoryTransaction>())
            .count
    }

    /// A session with `workout` stored and open.
    private func opened() async -> AppSession {
        let session = AppSession(workout: workout, store: relaunch(), namer: .muscleGroupsOnly)
        session.save(workout)
        await session.writesLanded()
        return session
    }

    /// Each way the workout screen changes a workout.
    enum Edit: CaseIterable {
        case add
        case delete
        case move
        case step
        case join
        case leave
        case rename

        func apply(to workout: inout Workout) throws {
            let rows = workout.exercises
            switch self {
            case .add:
                let added = try #require(Exercise.builtIn(id: "pull-up"))
                workout.exercises.append(WorkoutExercise(exercise: added, weightUnit: .pounds))
            case .delete: workout.remove(rows[2].id)
            case .move: workout.move(rows[2].id, to: .before(rows[0].id))
            case .step:
                var row = rows[0]
                row.setWeight(100)
                workout.update(row)
            case .join: workout.join(rows[2].id, .above)
            case .leave: workout.leaveSuperset(rows[0].id)
            case .rename: workout.name = "Push"
            }
        }
    }

    /// SwiftUI can draw the list while it is being told of a change, and isn't told again.
    @Test("A screen that draws as it hears of an edit draws the edited workout")
    func editIsInPlaceWhenHeard() {
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        var edited = workout
        edited.move(workout.exercises[2].id, to: .before(workout.exercises[0].id))
        let drawn = Mutex<Workout?>(nil)
        withObservationTracking { _ = session.current } onChange: {
            let heard = MainActor.assumeIsolated { session.current }
            drawn.withLock { $0 = heard }
        }

        session.edit(workout.id, to: edited)

        #expect(drawn.withLock { $0 } == edited)
    }

    @Test(
        "Each edit saves once, and a relaunch opens the workout with it",
        arguments: Edit.allCases,
    )
    func eachEditSavesOnce(_ edit: Edit) async throws {
        let session = await opened()
        let before = try saves()
        var edited = workout
        try edit.apply(to: &edited)
        try #require(edited != workout)
        session.edit(workout.id, to: edited)
        await session.writesLanded()
        #expect(session.current == edited)
        #expect(try saves() - before == 1)
        #expect(try await relaunch().launch(weightUnit: .pounds).workout == edited)
    }

    @Test("A workout opened and left alone is never saved")
    func leftAloneSavesNothing() async throws {
        let session = await opened()
        let before = try saves()
        await session.startNew()
        await session.writesLanded()
        #expect(session.current.isEmpty)
        #expect(try saves() == before)
    }

    @Test("An edit to a new workout, as a name typed, keeps Add exercise from rising by itself")
    func editSpendsTheRaise() async {
        let session = await opened()
        await session.startNew(from: WorkoutFilter(muscleGroups: [.legs]))
        var edited = session.current
        edited.name = "Leg day"
        session.edit(edited.id, to: edited)
        await session.takeAddExerciseOnShow(after: .zero) { false }
        #expect(session.addExercise == nil, "The sheet rose over a name being typed")
    }

    @Test("A write that changes nothing saves nothing, and its screen settles nothing")
    func unchangedSavesNothing() async throws {
        let session = await opened()
        let before = try saves()
        session.edit(workout.id, to: workout) { _ in Issue.record("Stored an unchanged workout") }
        await session.writesLanded()
        #expect(try saves() == before)
    }

    @Test("A late edit from the screen of a workout left changes neither it nor the open one")
    func lateEditChangesNothing() async throws {
        let session = await opened()
        await session.startNew()
        let open = session.current
        let before = try saves()
        var (left, next) = (workout, open)
        left.name = "Typed as it went"
        next.name = "Typed as it went"
        session.edit(workout.id, to: left)
        session.edit(workout.id, to: next)
        await session.writesLanded()
        #expect(session.current == open)
        #expect(try saves() == before)
    }

    @Test("An edit made mid-workout is there at a relaunch, the workout still running")
    func editMidWorkoutSurvives() async throws {
        let session = await opened()
        session.start(on: workout.id)
        var edited = workout
        try Edit.step.apply(to: &edited)
        session.edit(workout.id, to: edited)
        await session.writesLanded()
        let launch = try await relaunch().launch(weightUnit: .pounds)
        #expect(launch.workout == edited)
        #expect(launch.workoutSession == session.workoutSession)
        #expect(launch.workoutSession?.isInProgress == true)
    }
}
