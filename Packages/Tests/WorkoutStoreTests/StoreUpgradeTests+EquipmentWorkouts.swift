import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

extension StoreUpgradeTests {
    private struct V24Store {
        let blocks = Equipment.newID()
        let dowel = Equipment.newID()
        let createdID = CreatedExercise.newID()
        let workoutID = UUID()
        let deadliftRow = UUID()
        let dowelRow = UUID()
        let finishedID = UUID()
        let runningID = UUID()
    }

    private static let deadliftID = "romanian-deadlift"

    /// A store in V24's shape, as two people's are: pieces Blocks and Dowel; a created exercise
    /// using the dowel alone; Romanian deadlift customized to dumbbells and the blocks; a
    /// workout with a row of each, the deadlift at 25 lb and the dowel's with no weight; a
    /// finished session of it, and one in progress with the deadlift's first set logged.
    private static func writeV24(at url: URL) throws -> V24Store {
        let ids = V24Store()
        let schema = Schema(versionedSchema: StoreSchemaV24.self)
        let old = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: url),
        )
        let context = ModelContext(old)
        for (position, (id, name)) in [(ids.blocks, "Blocks"), (ids.dowel, "Dowel")].enumerated() {
            let piece = StoreSchemaV24.StoredEquipment(id: id.rawValue)
            piece.name = name
            piece.createdAt = Date(timeIntervalSinceReferenceDate: Double(position))
            context.insert(piece)
        }
        let created = StoreSchemaV23.StoredExercise(id: ids.createdID)
        created.name = "Dowel overhead press"
        created.equipment = ids.dowel.rawValue
        context.insert(created)
        let customized = StoreSchemaV23.StoredCustomization(exerciseID: deadliftID)
        customized.changed = "equipment"
        customized.equipment = "dumbbells,\(ids.blocks.rawValue)"
        customized.editedAt = Date(timeIntervalSinceReferenceDate: 6)
        context.insert(customized)
        let workout = StoreSchemaV16.StoredWorkout(id: ids.workoutID)
        workout.name = "Hinges and a press with the dowel"
        workout.editedAt = Date(timeIntervalSinceReferenceDate: 7)
        context.insert(workout)
        let rows = [(ids.deadliftRow, deadliftID), (ids.dowelRow, ids.createdID)]
        for (position, (id, exercise)) in rows.enumerated() {
            let row = StoreSchemaV16.StoredWorkoutExercise(
                id: id,
                exerciseID: exercise,
                position: position,
            )
            row.sets = 3
            row.reps = 10
            if exercise == deadliftID {
                row.weight = 25
                row.weightUnit = WeightUnit.pounds.rawValue
            }
            context.insert(row)
            row.workout = workout
        }
        writeSessions(ids, named: workout.name, in: context)
        try context.save()
        return ids
    }

    /// A finished session and one in progress, each with the deadlift's first set logged.
    private static func writeSessions(
        _ ids: V24Store,
        named name: String,
        in context: ModelContext,
    ) {
        for (id, ended) in [
            (ids.finishedID, Date(timeIntervalSinceReferenceDate: 50)),
            (ids.runningID, nil),
        ] {
            let session = StoreSchemaV21.StoredWorkoutSession(id: id)
            session.workoutID = ids.workoutID
            session.workoutName = name
            session.startedAt = Date(timeIntervalSinceReferenceDate: ended == nil ? 100 : 10)
            session.endedAt = ended
            context.insert(session)
            let set = StoreSchemaV21.StoredLoggedSet(id: UUID())
            set.rowID = ids.deadliftRow
            set.exerciseID = deadliftID
            set.round = 1
            set.reps = 10
            set.weight = 25
            set.weightUnit = WeightUnit.pounds.rawValue
            set.plannedReps = 10
            set.plannedWeight = 25
            set.plannedWeightUnit = WeightUnit.pounds.rawValue
            set.loggedAt = session.startedAt.addingTimeInterval(5)
            context.insert(set)
            set.workoutSession = session
        }
    }

    /// The test between two people's stored workouts and logs and the update to V25.
    @Test("A V24 store's workout, its log, and the one in progress open under V25 as they were")
    func upgradeBeforePropertiesKeepsWorkouts() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let ids = try Self.writeV24(at: url)

        let store = try Self.current(at: url)
        let exercises = try await store.exercises()
        #expect(exercises.equipment.name(of: ids.blocks) == "Blocks")
        #expect(exercises.equipment.name(of: ids.dowel) == "Dowel")
        #expect(exercises.exercise(id: Self.deadliftID)?.equipment == [.dumbbells, ids.blocks])
        let launch = try await store.launch(weightUnit: .pounds)
        let workout = try #require(launch.workout)
        #expect(workout.id == ids.workoutID)
        #expect(workout.name == "Hinges and a press with the dowel")
        #expect(workout.exercises.map(\.id) == [ids.deadliftRow, ids.dowelRow])
        #expect(workout.exercises.map(\.exercise.equipment) == [
            [.dumbbells, ids.blocks],
            [ids.dowel],
        ])
        #expect(workout.exercises.map(\.plan.weight) == [Weight(25, .pounds), nil])
        let running = try #require(launch.workoutSession)
        #expect(running.id == ids.runningID)
        #expect(running.sets.map(\.numbers.weight) == [Weight(25, .pounds)])
        let finished = try await store.finishedWorkoutSessions()
        #expect(finished.map(\.id) == [ids.finishedID])
        #expect(finished.first?.sets.map(\.numbers.weight) == [Weight(25, .pounds)])

        // Weight turned on for the dowel changes neither the deadlift's row nor a logged set.
        var dowel = try #require(exercises.equipment.created(ids.dowel))
        dowel.property = .weight
        try await store.save(dowel)
        let reopened = try Self.current(at: url)
        let after = try #require(try await reopened.launch(weightUnit: .pounds).workout)
        #expect(after.exercises.first?.plan.weight == Weight(25, .pounds))
        #expect(after.exercises.map(\.exercise.load) == [.pair, .single])
        #expect(try await reopened.finishedWorkoutSessions() == finished)
    }
}
