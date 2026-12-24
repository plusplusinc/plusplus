import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// Distances through a relaunch: a second store over the same container.
@Suite("Store distances")
struct StoreDistanceTests {
    private let container: ModelContainer

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    private static func distance(_ amount: Double, _ unit: DistanceUnit) -> SetNumbers {
        SetNumbers(target: .distance(Distance(amount, unit)), weight: nil)
    }

    @Test("A row's distance, its sets' own, its logged sets, and its own numbers all reopen")
    func roundTrip() async throws {
        var run = try DistanceTests.row("running", in: .pounds)
        run.plan.sets = 3
        run.setVariable(true, .target)
        run.set(.target, round: 2, to: 1.5)
        let rower = try DistanceTests.row("rowing", in: .pounds)
        let workout = Workout(name: "Cardio", exercises: [run, rower])
        try await relaunch().save(workout)
        let first = PlannedSet(row: run.id, round: 1, side: nil)
        let second = PlannedSet(row: run.id, round: 2, side: nil)
        let live = LiveWorkout(
            workout: workout,
            workoutSession: WorkoutSession(
                workoutID: workout.id,
                workoutName: workout.name,
                startedAt: SetNumbersTests.at(0),
            ),
        )
        let logged = try #require(live.handling(
            .did(.log(first, done: Self.distance(1.2, .miles))),
            at: SetNumbersTests.at(20),
        ))
        let held = try #require(logged.handling(
            .did(.change(second, to: Self.distance(2, .miles))),
            at: SetNumbersTests.at(30),
        ))
        try await relaunch().save(held.workoutSession)

        let launch = try await relaunch().launch(weightUnit: .pounds)
        #expect(launch.workout == workout)
        #expect(launch.workoutSession == held.workoutSession)
        #expect(launch.workoutSession?.ownNumbers?.target == .distance(Distance(2, .miles)))
        #expect(launch.workoutSession?.sets.first?.plannedNumbers == Self.distance(1, .miles))
    }

    @Test("Time and distance keep their own numbers as the measure turns from one to the other")
    func measureThereAndBack() async throws {
        var sled = CreatedExercise(name: "Sled push", muscleGroups: [.legs], measure: .distance)
        try await relaunch().save(sled)
        var row = WorkoutExercise(exercise: Exercise(created: sled), weightUnit: .pounds)
        row.plan.target = .distance(Distance(0.3, .miles))
        let workout = Workout(name: "Sled", exercises: [row])
        try await relaunch().save(workout)
        sled.measure = .time
        try await relaunch().save(sled)
        var timed = try #require(try await relaunch().workout(workout.id, weightUnit: .pounds))
        #expect(timed.exercises[0].plan.target.isTime)
        timed.exercises[0].plan.sets = 4
        try await relaunch().save(timed)
        sled.measure = .distance
        try await relaunch().save(sled)
        let back = try #require(try await relaunch().workout(workout.id, weightUnit: .pounds))
        #expect(back.exercises[0].plan.target == .distance(Distance(0.3, .miles)))
        #expect(back.exercises[0].plan.sets == 4)
    }

    @Test("A distance in a unit this build doesn't know reads as the exercise's own start")
    func unknownUnit() async throws {
        let row = try DistanceTests.row("running", in: .pounds)
        let workout = Workout(name: "Run", exercises: [row])
        try await relaunch().save(workout)
        let context = ModelContext(container)
        let stored = try #require(
            try context.fetch(FetchDescriptor<StoredWorkoutExercise>()).first,
        )
        (stored.distance, stored.distanceUnit) = (3, "furlong")
        try context.save()
        let read = try await relaunch().workout(workout.id, weightUnit: .pounds)
        #expect(read?.exercises.first?.plan.target == .distance(Distance(1, .miles)))
    }
}
