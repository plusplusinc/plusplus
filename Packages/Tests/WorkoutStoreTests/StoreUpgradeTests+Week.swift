import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

extension StoreUpgradeTests {
    @Test("A V17 store opens with its workouts and finishes intact and no week plan")
    func upgradeBeforeWeekPlan() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let workoutID = UUID()
        let sessionID = UUID()

        do {
            let schema = Schema(versionedSchema: StoreSchemaV17.self)
            let old = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(schema: schema, url: url),
            )
            let context = ModelContext(old)
            let workout = StoreSchemaV16.StoredWorkout(id: workoutID)
            workout.name = "Upper"
            workout.editedAt = Date(timeIntervalSinceReferenceDate: 1)
            context.insert(workout)
            let row = StoreSchemaV16.StoredWorkoutExercise(
                id: UUID(),
                exerciseID: "push-up",
                position: 0,
            )
            context.insert(row)
            row.workout = workout
            let finished = StoreSchemaV15.StoredWorkoutSession(id: sessionID)
            finished.workoutID = workoutID
            finished.workoutName = "Upper"
            finished.startedAt = Date(timeIntervalSinceReferenceDate: 0)
            finished.endedAt = Date(timeIntervalSinceReferenceDate: 0.5)
            context.insert(finished)
            try context.save()
        }

        let store = try Self.current(at: url)
        let workout = try #require(try await store.launch(weightUnit: .pounds).workout)
        #expect(workout.id == workoutID)
        #expect(workout.name == "Upper")
        #expect(workout.exercises.map(\.exercise.id) == ["push-up"])
        #expect(try await store.finishedWorkoutSessions().map(\.id) == [sessionID])
        let empty = try await store.weekPlan()
        #expect(empty.trainingDays.isEmpty && empty.order.isEmpty)
        let seed = try #require(empty.seed)
        // And it takes a plan once opened, Loop until Shuffle is chosen, its seed holding.
        var plan = empty
        plan.trainingDays = [2]
        plan.add(workoutID)
        try await store.save(plan)
        let read = try await Self.current(at: url).weekPlan()
        #expect(read.order == [workoutID])
        #expect(read.ordering == .loop)
        #expect(read.seed == seed)
    }

    @Test("A V18 store opens with its week plan intact, on Loop, and takes Shuffle")
    func upgradeBeforeShuffle() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let workoutIDs = [UUID(), UUID()]
        let started = Date(timeIntervalSinceReferenceDate: 100)

        do {
            let schema = Schema(versionedSchema: StoreSchemaV18.self)
            let old = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(schema: schema, url: url),
            )
            let context = ModelContext(old)
            for (index, id) in workoutIDs.enumerated() {
                let workout = StoreSchemaV16.StoredWorkout(id: id)
                workout.name = "Workout \(index)"
                workout.editedAt = Date(timeIntervalSinceReferenceDate: 1)
                context.insert(workout)
                let row = StoreSchemaV16.StoredWorkoutExercise(
                    id: UUID(),
                    exerciseID: "push-up",
                    position: 0,
                )
                context.insert(row)
                row.workout = workout
            }
            let plan = StoreSchemaV18.StoredWeekPlan(id: UUID())
            plan.trainingDays = "2,5"
            plan.workoutOrder = workoutIDs.map(\.uuidString).joined(separator: ",")
            plan.startedAt = started
            plan.editedAt = started
            context.insert(plan)
            try context.save()
        }

        let store = try Self.current(at: url)
        let plan = try await store.weekPlan()
        let seed = try #require(plan.seed)
        #expect(plan == WeekPlan(
            trainingDays: [2, 5],
            order: workoutIDs,
            startedAt: started,
            seed: seed,
        ))
        #expect(plan.ordering == .loop)
        #expect(plan.shuffle == nil)
        // The seed given at the first read holds after a relaunch, Shuffle still unchosen.
        #expect(try await Self.current(at: url).weekPlan() == plan)
        var shuffled = plan
        shuffled.choose(.shuffle, finishes: [])
        try await store.save(shuffled)
        #expect(try await store.weekPlan() == shuffled)
    }
}
