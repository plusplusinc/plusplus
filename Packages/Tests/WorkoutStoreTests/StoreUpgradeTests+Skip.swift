import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

extension StoreUpgradeTests {
    @Test("A V12 store opens with no rest skipped, a skip's cut kept, then keeps a skip")
    func upgradeBeforeSkip() async throws {
        let url = try StoreFile.newURL()
        defer { StoreFile.remove(url) }
        let rowID = UUID()

        do {
            let schema = Schema(versionedSchema: RoutineSchemaV12.self)
            let old = try StoreFile.open(schema, at: url)
            let context = ModelContext(old)
            let workout = RoutineSchemaV7.StoredRoutine(id: UUID())
            workout.editedAt = Date(timeIntervalSinceReferenceDate: 1)
            context.insert(workout)
            let row = RoutineSchemaV7.StoredRoutineExercise(
                id: rowID,
                exerciseID: "push-up",
                position: 0,
            )
            context.insert(row)
            row.routine = workout
            let workoutSession = RoutineSchemaV12.StoredWorkout(id: UUID())
            workoutSession.routineID = workout.id
            workoutSession.startedAt = Date(timeIntervalSinceReferenceDate: 2)
            context.insert(workoutSession)
            // A rest skipped under V12: its cut stored as the adjustment.
            let set = RoutineSchemaV12.StoredSet(id: UUID())
            set.rowID = rowID
            set.exerciseID = "push-up"
            set.reps = 10
            set.plannedReps = 10
            set.clockWhenLogged = 30
            set.restAdjustment = -40
            context.insert(set)
            set.workout = workoutSession
            try context.save()
        }

        let current = try StoreFile.openCurrent(at: url)
        let store = Store(modelContainer: current)
        var workoutSession = try #require(try await store.launch(weightUnit: .pounds)
            .workoutSession)
        #expect(workoutSession.sets.map(\.restSkippedAt) == [nil])
        #expect(workoutSession.sets.map(\.restAdjustment) == [-40])
        #expect(workoutSession.sets.map(\.clockWhenLogged) == [30])

        workoutSession.sets[0].restSkippedAt = 42.5
        try await store.save(workoutSession)
        let relaunched = try await Store(modelContainer: current)
            .launch(weightUnit: .pounds).workoutSession
        #expect(relaunched?.sets.map(\.restSkippedAt) == [42.5])
        #expect(relaunched?.sets.map(\.restAdjustment) == [-40])
    }
}
