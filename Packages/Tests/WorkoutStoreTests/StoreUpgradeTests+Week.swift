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
        #expect(try await store.weekPlan() == WeekPlan())
        // And it takes a plan once opened.
        try await store.save(WeekPlan(trainingDays: [2], order: [workoutID]))
        #expect(try await store.weekPlan().order == [workoutID])
    }
}
