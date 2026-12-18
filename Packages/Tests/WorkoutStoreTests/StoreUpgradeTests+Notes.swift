import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

extension StoreUpgradeTests {
    /// What `writeV21` stores.
    private struct V21Store {
        let workoutID = UUID()
        let createdRowID = UUID()
        let builtInRowID = UUID()
        let finishedID = UUID()
        let runningID = UUID()
        let createdID = CreatedExercise.newID()
        static let builtInID = "barbell-bench-press"
    }

    private static func time(_ seconds: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    /// A store in V21's shape: a created "Cable fly" working chest and shoulders with a cable
    /// machine's nearest kit, timed and per side; bench press customized in every setting; a
    /// workout of a row of each, in a week plan; a finished session; and one in progress with a
    /// set of each row logged.
    private static func writeV21(at url: URL) throws -> V21Store {
        let ids = V21Store()
        let schema = Schema(versionedSchema: StoreSchemaV21.self)
        let old = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: url),
        )
        let context = ModelContext(old)
        writeExercises(ids, in: context)
        writeWorkout(ids, in: context)
        try context.save()
        return ids
    }

    private static func writeExercises(_ ids: V21Store, in context: ModelContext) {
        let created = StoreSchemaV15.StoredExercise(id: ids.createdID)
        created.name = "Cable fly"
        created.muscleGroups = "chest,shoulders"
        created.equipment = "band,bench"
        created.measure = "time"
        created.isPerSide = true
        created.createdAt = time(5)
        context.insert(created)
        let customized = RoutineSchemaV10.StoredCustomization(exerciseID: V21Store.builtInID)
        customized.changed = "name,muscle-groups,equipment,measure,per-side"
        customized.name = "Flat press"
        customized.muscleGroups = "chest,arms"
        customized.equipment = "dumbbells,bench"
        customized.measure = "time"
        customized.isPerSide = true
        customized.editedAt = time(6)
        context.insert(customized)
    }

    private static func writeWorkout(_ ids: V21Store, in context: ModelContext) {
        let workout = StoreSchemaV16.StoredWorkout(id: ids.workoutID)
        workout.name = "Upper body push with shoulder prehab"
        workout.editedAt = time(1)
        context.insert(workout)
        for (position, (id, exercise)) in [
            (ids.createdRowID, ids.createdID), (ids.builtInRowID, V21Store.builtInID),
        ].enumerated() {
            let row = StoreSchemaV16.StoredWorkoutExercise(
                id: id,
                exerciseID: exercise,
                position: position,
            )
            row.sets = 4
            row.seconds = 45
            row.weight = position == 0 ? nil : 25
            row.weightUnit = position == 0 ? nil : WeightUnit.pounds.rawValue
            row.rest = 75
            row.isRestAuto = false
            context.insert(row)
            row.workout = workout
        }
        let plan = StoreSchemaV20.StoredWeekPlan(id: UUID())
        plan.trainingDays = "2"
        plan.workoutOrder = ids.workoutID.uuidString
        context.insert(plan)
        for (id, ended) in [(ids.finishedID, time(0.5)), (ids.runningID, nil)] {
            let session = StoreSchemaV21.StoredWorkoutSession(id: id)
            session.workoutID = ids.workoutID
            session.workoutName = "Upper body push with shoulder prehab"
            session.startedAt = ended == nil ? time(100) : time(0)
            session.endedAt = ended
            context.insert(session)
            guard ended == nil else { continue }
            for (index, (rowID, exercise)) in [
                (ids.createdRowID, ids.createdID), (ids.builtInRowID, V21Store.builtInID),
            ].enumerated() {
                let set = StoreSchemaV21.StoredLoggedSet(id: UUID())
                set.rowID = rowID
                set.exerciseID = exercise
                set.exerciseName = index == 0 ? "Cable fly" : "Flat press"
                set.position = index
                set.round = 1
                set.side = Side.left.rawValue
                set.seconds = 40
                set.plannedSeconds = 45
                set.loggedAt = time(110 + 50 * Double(index))
                context.insert(set)
                set.workoutSession = session
            }
        }
    }

    /// The test between two people's stored exercises and the update to V22. V22 declares the
    /// created exercise's model again, which carries V15's renamed `muscleGroups`, so its
    /// groups in particular are read back.
    @Test("A V21 store opens under V22 with every setting kept and no notes, then keeps a note")
    func upgradeBeforeNotes() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let ids = try Self.writeV21(at: url)

        let store = try Self.current(at: url)
        let exercises = try await store.exercises()
        let created = try #require(exercises.created(id: ids.createdID))
        #expect(created.settings == ExerciseSettings(
            name: "Cable fly",
            muscleGroups: [.chest, .shoulders],
            equipment: [.band, .bench],
            measure: .time,
            isPerSide: true,
        ))
        #expect(created.createdAt == Self.time(5))
        let builtIn = try #require(exercises.exercise(id: V21Store.builtInID))
        #expect(builtIn.settings == ExerciseSettings(
            name: "Flat press",
            muscleGroups: [.chest, .arms],
            equipment: [.dumbbells, .bench],
            measure: .time,
            isPerSide: true,
        ))
        #expect(exercises.all.allSatisfy { $0.note.isEmpty })

        let launch = try await store.launch(weightUnit: .pounds)
        let rows = try #require(launch.workout?.exercises)
        #expect(rows.map(\.id) == [ids.createdRowID, ids.builtInRowID])
        #expect(rows.map(\.exercise.name) == ["Cable fly", "Flat press"])
        #expect(rows.map(\.plan.sets) == [4, 4])
        #expect(rows.map(\.plan.target) == [.time(seconds: 45), .time(seconds: 45)])
        #expect(rows[1].plan.weight == Weight(25, .pounds))
        let session = try #require(launch.workoutSession)
        #expect(session.id == ids.runningID)
        #expect(session.sets.map(\.exerciseName) == ["Cable fly", "Flat press"])
        #expect(session.sets.map(\.numbers.target) == [.time(seconds: 40), .time(seconds: 40)])
        #expect(try await store.finishedWorkoutSessions().map(\.id) == [ids.finishedID])
        #expect(try await store.weekPlan().order == [ids.workoutID])

        // A note on each survives a second open, and changes no setting.
        var noted = created
        noted.note = "Seat on 4"
        try await store.save(noted)
        try await store.saveNote("Elbows tucked", ofBuiltIn: V21Store.builtInID)
        let reopened = try await Self.current(at: url).exercises()
        #expect(reopened.exercise(id: ids.createdID)?.note == "Seat on 4")
        #expect(reopened.created(id: ids.createdID)?.settings == created.settings)
        #expect(reopened.exercise(id: V21Store.builtInID)?.note == "Elbows tucked")
        #expect(reopened.exercise(id: V21Store.builtInID)?.settings == builtIn.settings)
    }
}
