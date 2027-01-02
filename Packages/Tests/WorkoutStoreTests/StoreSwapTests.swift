import Foundation
import SwiftData
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// A row whose exercise was swapped, as the store holds it. A relaunch is a second store over the
/// same container: it sees only what was saved.
@Suite("Workout store, swapped exercises")
struct StoreSwapTests: StoreFixture {
    let container: ModelContainer

    init() throws {
        container = try .inMemory()
    }

    private func storedRow(_ id: UUID) throws -> StoredWorkoutExercise {
        try #require(try ModelContext(container).fetch(FetchDescriptor<StoredWorkoutExercise>())
            .first { $0.id == id })
    }

    @Test("Swapped mid-workout, the row reopens as the new exercise, its logged sets as the old")
    func reopens() async throws {
        var workout = try Workout(name: "Upper", exercises: [
            .builtIn("Plank"),
            .builtIn("Push-up") {
                $0.target = .reps(17)
                $0.rest = .byHand(seconds: 75)
            },
            .builtIn("Pull-up"),
        ])
        let row = workout.exercises[1]
        workout.join(row.id, .below)
        workout.startSection(at: row.id)
        let logged = WorkoutSession(
            workoutID: workout.id,
            workoutName: "Upper",
            startedAt: Self.at(10),
        ).logging(PlannedSet(row: row.id, round: 1, side: nil), of: row, at: Self.at(20))
        let store = relaunch()
        try await store.save(workout, at: Self.at(1))
        try await store.save(logged)
        try workout.swap(row.id, for: .builtIn("Dumbbell row"), in: .builtIn)
        try await store.save(workout, at: Self.at(30))

        let launch = try await relaunch().launch(weightUnit: .pounds)
        #expect(launch.workout == workout)
        #expect(launch.workout?.exercises[1].exercise.name == "Dumbbell row")
        #expect(launch.workout?.exercises[1].sectionID == workout.sections.last?.id)
        #expect(launch.workoutSession == logged)
        #expect(launch.workoutSession?.sets.first?.exerciseID == row.exercise.id)
        #expect(launch.workoutSession?.sets.first?.exerciseName == "Push-up")
    }

    @Test(
        "Reopened partway, it reads in the same parts, each the same row as before",
        arguments: [PartsFixture.firstOfSuperset, .secondOfSuperset, .swappedBack],
    )
    func partsReopen(fixture: PartsFixture) async throws {
        let live = try fixture.live()
        let store = relaunch()
        try await store.save(live.workout, at: Self.at(1))
        try await store.save(live.workoutSession)
        let launch = try await relaunch().launch(weightUnit: .pounds)
        let reopened = try LiveWorkout(
            workout: #require(launch.workout),
            workoutSession: #require(launch.workoutSession),
        )
        #expect(reopened.parts.isSplit)
        #expect(reopened.parts.shown == live.parts.shown)
    }

    @Test("None of the old exercise's numbers stay stored for the new one to come back with")
    func oldNumbersGo() async throws {
        var workout = try Workout(exercises: [.builtIn("Biceps curl")])
        workout.exercises[0].setVariable(true, .target)
        workout.exercises[0].setVariable(true, .weight)
        let id = workout.exercises[0].id
        let store = relaunch()
        try await store.save(workout)
        try workout.swap(id, for: .builtIn("Plank"), in: .builtIn)
        try await store.save(workout)
        let stored = try storedRow(id)
        #expect(stored.seconds != nil)
        #expect(stored.reps == nil)
        #expect(stored.setReps == nil)
        #expect(stored.weight == nil)
        #expect(stored.weightUnit == nil)
        #expect(stored.setWeights == nil)
        #expect(try await relaunch().launch(weightUnit: .pounds).workout == workout)
    }

    @Test("A row swapped to an exercise deleted meanwhile stays as stored, at its place")
    func exerciseGone() async throws {
        var workout = try Workout(exercises: [.builtIn("Push-up"), .builtIn("Plank")])
        let before = workout
        let store = relaunch()
        try await store.save(workout)
        let gone = CreatedExercise(name: "Depth pushup", muscleGroups: [], measure: .time)
        workout.swap(
            workout.exercises[0].id,
            for: WorkoutExercise(exercise: Exercise(created: gone), weightUnit: .pounds),
            in: .builtIn,
        )
        workout.exercises.reverse()
        try await store.save(workout)
        #expect(try await relaunch().launch(weightUnit: .pounds).workout?.exercises
            == before.exercises.reversed())
    }
}
