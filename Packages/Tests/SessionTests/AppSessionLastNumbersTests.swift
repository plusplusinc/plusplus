import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// An add starts at the numbers last set for its exercise in any workout, or last logged for it
/// (`AppSession.newRow(of:weightUnit:)`); how the two become a plan is `StartingPlanTests`'. A
/// relaunch is a second session on a second store over the same container.
@Suite("An added exercise's starting numbers")
struct AppSessionLastNumbersTests {
    private let container: ModelContainer
    private let squat: Exercise
    /// 3 × 8 at 45 lb.
    private let set = ExercisePlan(sets: 3, target: .reps(8), weight: Weight(45, .pounds))

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
        squat = try #require(Exercise.builtIn(id: "goblet-squat"))
    }

    /// A session as a launch leaves it, on `workout`, with everything stored read.
    private func launch(on workout: Workout = Workout()) async throws -> AppSession {
        let store = Store(modelContainer: container)
        let session = try await AppSession(
            workout: workout,
            exercises: store.exercises(),
            store: store,
            namer: .muscleGroupsOnly,
        )
        await session.refreshRecent(weightUnit: .pounds)
        await session.readLastNumbers()
        await session.refreshLog()
        return session
    }

    /// Adds `exercise` to the open workout, as the workout screen does.
    @discardableResult
    private func add(_ exercise: Exercise, to session: AppSession) -> WorkoutExercise {
        let row = session.newRow(of: exercise, weightUnit: .pounds)
        var workout = session.current
        workout.exercises.append(row)
        session.save(workout)
        return row
    }

    /// Sets the open workout's row at `index` to `plan`, as its sheet does.
    private func edit(_ session: AppSession, row index: Int = 0, to plan: ExercisePlan) {
        var workout = session.current
        workout.exercises[index].plan = plan
        session.save(workout)
    }

    private func start(_ session: AppSession, of exercise: Exercise? = nil) -> ExercisePlan {
        session.newRow(of: exercise ?? squat, weightUnit: .pounds).plan
    }

    /// Starts the open workout and logs its first set at `reps` and `weight`.
    private func log(_ session: AppSession, reps: Int, weight: Double) throws {
        session.start(on: session.current.id)
        let current = try #require(session.live?.currentSet)
        session.send(.did(.log(
            current,
            done: SetNumbers(target: .reps(reps), weight: Weight(weight, .pounds)),
        )))
    }

    @Test("Never used, or only added, it starts at its defaults")
    func neverSet() async throws {
        let session = try await launch()
        #expect(add(squat, to: session).plan == squat.defaultPlan(in: .pounds))
        #expect(start(session) == squat.defaultPlan(in: .pounds))
        await session.writesLanded()
        #expect(try await Store(modelContainer: container).lastNumbers().isEmpty)
    }

    @Test("Set in one workout, it starts so in another, before and after a relaunch")
    func setInAnotherWorkout() async throws {
        let session = try await launch()
        add(squat, to: session)
        edit(session, to: set)
        await session.startNew()
        #expect(add(squat, to: session).plan == set)
        await session.writesLanded()
        #expect(try await start(launch()) == set)
    }

    @Test("Added twice, the second starts at the first's numbers, and each keeps its own")
    func addedTwice() async throws {
        let session = try await launch()
        add(squat, to: session)
        edit(session, to: set)
        #expect(add(squat, to: session).plan == set)
        var heavier = set
        heavier.weight = Weight(60, .pounds)
        edit(session, row: 1, to: heavier)
        #expect(session.current.exercises.map(\.plan) == [set, heavier])
        #expect(start(session) == heavier)
    }

    @Test("Editing an older workout counts; renaming one doesn't, nor changes another's numbers")
    func editsInTurn() async throws {
        let session = try await launch()
        add(squat, to: session)
        edit(session, to: set)
        let first = session.current
        await session.startNew()
        add(squat, to: session)
        var lighter = set
        lighter.weight = Weight(25, .pounds)
        edit(session, to: lighter)
        let second = session.current
        await session.open(first.id, weightUnit: .pounds)
        var renamed = session.current
        renamed.name = "Legs"
        session.save(renamed)
        #expect(start(session) == lighter)
        var most = set
        most.sets = 5
        edit(session, to: most)
        #expect(start(session) == most)
        await session.writesLanded()
        let stored = try await Store(modelContainer: container)
            .workout(second.id, weightUnit: .pounds)
        #expect(stored?.exercises.map(\.plan) == second.exercises.map(\.plan))
    }

    @Test("Logged at numbers other than the plan's, it starts at those, in progress and after")
    func loggedOffPlan() async throws {
        let session = try await launch()
        add(squat, to: session)
        edit(session, to: set)
        try log(session, reps: 6, weight: 50)
        let done = ExercisePlan(sets: 3, target: .reps(6), weight: Weight(50, .pounds))
        #expect(start(session) == done)
        #expect(session.current.exercises.map(\.plan) == [set])
        session.finish()
        await session.writesLanded()
        let relaunched = try await launch()
        #expect(start(relaunched) == done)
        // Deleted from Log, its numbers go with it, and those last set count again.
        let logged = try #require(relaunched.log?.workoutSessions.first)
        await relaunched.deleteWorkoutSession(logged.id)
        #expect(start(relaunched) == set)
    }

    @Test("A workout discarded leaves none of the numbers it logged")
    func discarded() async throws {
        let session = try await launch()
        add(squat, to: session)
        try log(session, reps: 6, weight: 50)
        session.send(.did(.discard))
        #expect(start(session) == squat.defaultPlan(in: .pounds))
    }

    @Test("With its workout deleted, an exercise still starts at the numbers set there")
    func workoutDeleted() async throws {
        let session = try await launch()
        add(squat, to: session)
        edit(session, to: set)
        await session.writesLanded()
        try await Store(modelContainer: container).deleteWorkout(session.current.id)
        #expect(try await start(launch()) == set)
    }

    @Test("Set, then deleted before its workout was ever saved, its numbers still land")
    func setAndDeletedAtOnce() async throws {
        let session = try await launch()
        // One after another with no wait, so only the last save, of an empty workout, lands.
        add(squat, to: session)
        edit(session, to: set)
        session.save(Workout(id: session.current.id))
        await session.writesLanded()
        #expect(try await start(launch()) == set)
    }

    @Test("A created exercise keeps its own, through a customize, until it is deleted")
    func createdExercise() async throws {
        let session = try await launch()
        let created = CreatedExercise(
            name: "Landmine press",
            muscleGroups: [.shoulders],
            equipment: [.barbell],
        )
        let press = await session.create(created)
        add(press, to: session)
        edit(session, to: set)
        // To time: the row reads a time nobody set, which is no number last set.
        var settings = created.settings
        settings.measure = .time
        await session.customize(created.id, to: settings, weightUnit: .pounds)
        let timed = try #require(session.exercises.exercise(id: created.id))
        #expect(start(session, of: timed).target == timed.defaultPlan(in: .pounds).target)
        #expect(start(session, of: timed).weight == set.weight)
        settings.measure = .reps
        await session.customize(created.id, to: settings, weightUnit: .pounds)
        #expect(start(session, of: press) == set)

        await session.deleteExercise(created.id, weightUnit: .pounds)
        add(squat, to: session)
        await session.writesLanded()
        #expect(try await Store(modelContainer: container).lastNumbers().isEmpty)
    }
}
