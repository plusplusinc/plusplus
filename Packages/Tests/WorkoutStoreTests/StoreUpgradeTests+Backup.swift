import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

extension StoreUpgradeTests {
    private struct V25Store {
        let piece = Equipment.newID()
        let createdID = CreatedExercise.newID()
        let workoutID = UUID()
        let rowIDs = [UUID(), UUID()]
        let finishedID = UUID()
        let runningID = UUID()
        let weekPlanID = UUID()
    }

    private static let squatID = "goblet-squat"

    /// A store in V25's shape holding one of each: a piece with a weight, a created exercise
    /// using it, a customized built-in with a note, a workout of the two, a finished session
    /// and one in progress, each with a set, and a week plan.
    private static func writeV25(at url: URL) throws -> V25Store {
        let ids = V25Store()
        let schema = Schema(versionedSchema: StoreSchemaV25.self)
        let old = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: url),
        )
        let context = ModelContext(old)
        let piece = StoreSchemaV25.StoredEquipment(id: ids.piece.rawValue)
        piece.name = "Sandbag"
        piece.property = "weight"
        context.insert(piece)
        let created = StoreSchemaV23.StoredExercise(id: ids.createdID)
        created.name = "Sandbag carry, long walk"
        created.equipment = ids.piece.rawValue
        context.insert(created)
        let customized = StoreSchemaV23.StoredCustomization(exerciseID: squatID)
        customized.changed = "name"
        customized.name = "Goblet squat, slow"
        customized.note = "Pause at the bottom"
        customized.editedAt = Date(timeIntervalSinceReferenceDate: 3)
        context.insert(customized)
        let workout = StoreSchemaV16.StoredWorkout(id: ids.workoutID)
        workout.name = "Legs and a carry"
        workout.editedAt = Date(timeIntervalSinceReferenceDate: 4)
        context.insert(workout)
        for (position, (id, exercise)) in zip(ids.rowIDs, [squatID, ids.createdID]).enumerated() {
            let row = StoreSchemaV16.StoredWorkoutExercise(
                id: id,
                exerciseID: exercise,
                position: position,
            )
            row.sets = 3
            row.reps = 8
            context.insert(row)
            row.workout = workout
        }
        writeSessions(ids, named: workout.name, in: context)
        let weekPlan = StoreSchemaV20.StoredWeekPlan(id: ids.weekPlanID)
        weekPlan.trainingDays = "2,5"
        weekPlan.workoutOrder = ids.workoutID.uuidString
        weekPlan.shuffleSeed = 11
        weekPlan.editedAt = Date(timeIntervalSinceReferenceDate: 5)
        context.insert(weekPlan)
        try context.save()
        return ids
    }

    /// A finished session and one in progress, each with the squat's first set logged.
    private static func writeSessions(
        _ ids: V25Store,
        named name: String,
        in context: ModelContext,
    ) {
        for (id, ended) in [(ids.finishedID, 50.0), (ids.runningID, nil)] {
            let session = StoreSchemaV21.StoredWorkoutSession(id: id)
            session.workoutID = ids.workoutID
            session.workoutName = name
            session.startedAt = Date(timeIntervalSinceReferenceDate: ended == nil ? 100 : 10)
            session.endedAt = ended.map(Date.init(timeIntervalSinceReferenceDate:))
            context.insert(session)
            let set = StoreSchemaV21.StoredLoggedSet(id: UUID())
            set.rowID = ids.rowIDs[0]
            set.exerciseID = squatID
            set.round = 1
            set.reps = 8
            set.plannedReps = 8
            set.loggedAt = session.startedAt.addingTimeInterval(5)
            context.insert(set)
            set.workoutSession = session
        }
    }

    @Test("""
    A V25 store opens under V26 with each thing as it was and no receipts, so everything is \
    owed and nothing as a delete
    """)
    func upgradeBeforeBackup() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let ids = try Self.writeV25(at: url)

        let store = try Self.current(at: url)
        let exercises = try await store.exercises()
        #expect(exercises.equipment.created(ids.piece)?.property == .weight)
        #expect(exercises.exercise(id: ids.createdID)?.equipment == [ids.piece])
        #expect(exercises.exercise(id: Self.squatID)?.name == "Goblet squat, slow")
        #expect(exercises.exercise(id: Self.squatID)?.note == "Pause at the bottom")
        let launch = try await store.launch(weightUnit: .pounds)
        #expect(launch.workout?.id == ids.workoutID)
        #expect(launch.workout?.exercises.map(\.id) == ids.rowIDs)
        #expect(launch.workoutSession?.id == ids.runningID)
        #expect(launch.workoutSession?.sets.count == 1)
        let finished = try await store.finishedWorkoutSessions()
        #expect(finished.map(\.id) == [ids.finishedID])
        #expect(finished.first?.sets.map(\.numbers.target) == [.reps(8)])
        let weekPlan = try await store.weekPlan()
        #expect(weekPlan.trainingDays == [2, 5])
        #expect(weekPlan.order == [ids.workoutID])

        #expect(try await store.backupOwners().isEmpty)
        let owed = try await store.backupOwed(to: "owner")
        #expect(owed.allSatisfy { !$0.isDelete })
        #expect(Set(owed.map(\.key)) == [
            ids.piece.rawValue, ids.createdID, Self.squatID, ids.workoutID.uuidString,
            ids.finishedID.uuidString, ids.weekPlanID.uuidString,
        ])
    }
}
