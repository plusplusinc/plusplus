import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

extension StoreUpgradeTests {
    @Test("A V11 store opens its workout with no count and no time added, then keeps both")
    func upgradeBeforeCount() async throws {
        let url = try StoreFile.newURL()
        defer { StoreFile.remove(url) }
        let rowID = UUID()

        do {
            let schema = Schema(versionedSchema: RoutineSchemaV11.self)
            let old = try StoreFile.open(schema, at: url)
            let context = ModelContext(old)
            let workout = RoutineSchemaV7.StoredRoutine(id: UUID())
            workout.editedAt = Date(timeIntervalSinceReferenceDate: 1)
            context.insert(workout)
            let row = RoutineSchemaV7.StoredRoutineExercise(
                id: rowID,
                exerciseID: "plank",
                position: 0,
            )
            context.insert(row)
            row.routine = workout
            let workoutSession = RoutineSchemaV11.StoredWorkout(id: UUID())
            workoutSession.routineID = workout.id
            workoutSession.startedAt = Date(timeIntervalSinceReferenceDate: 2)
            context.insert(workoutSession)
            let set = RoutineSchemaV11.StoredSet(id: UUID())
            set.rowID = rowID
            set.exerciseID = "plank"
            set.seconds = 30
            set.plannedSeconds = 30
            set.clockWhenLogged = 30
            context.insert(set)
            set.workout = workoutSession
            try context.save()
        }

        let current = try StoreFile.openCurrent(at: url)
        let store = Store(modelContainer: current)
        var workoutSession = try #require(try await store.launch(weightUnit: .pounds)
            .workoutSession)
        #expect(workoutSession.count == nil)
        #expect(workoutSession.sets.map(\.timeAdded) == [0])
        #expect(workoutSession.sets.map(\.clockWhenLogged) == [30])

        let count = SetCount(
            set: PlannedSet(row: rowID, round: 2, side: .left),
            startClock: 40,
            added: 15,
        )
        workoutSession.count = count
        workoutSession.sets[0].timeAdded = 15
        try await store.save(workoutSession)
        let relaunched = try await Store(modelContainer: current)
            .launch(weightUnit: .pounds).workoutSession
        #expect(relaunched?.count == count)
        #expect(relaunched?.sets.map(\.timeAdded) == [15])
    }
}
