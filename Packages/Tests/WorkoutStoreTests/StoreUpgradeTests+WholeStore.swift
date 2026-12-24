import Foundation
import Testing
@testable import WorkoutStore

/// A V26 store holding one of everything the app stores (`StoreWholeFixture`), opened under
/// today's plan: every stage after V26 together, each value read back through the store.
extension StoreUpgradeTests {
    private static func expectExercises(_ exercises: ExerciseList, _ ids: StoreWholeFixture) {
        let at = StoreWholeFixture.at
        #expect(exercises.equipment.created(ids.sandbag) == CreatedEquipment(
            id: ids.sandbag,
            name: "Sandbag",
            createdAt: at(1),
            property: .weight,
        ))
        #expect(exercises.equipment.created(ids.sliders) == CreatedEquipment(
            id: ids.sliders,
            name: "Sliders",
            createdAt: at(1),
            property: nil,
        ))
        #expect(exercises.created(id: ids.carry.exercise) == CreatedExercise(
            id: ids.carry.exercise,
            name: "Sandbag carry",
            muscleGroups: [.legs, .core],
            equipment: [ids.sandbag],
            kind: .conditioning,
            measure: .time,
            createdAt: at(2),
            note: "Chalk first",
        ))
        #expect(exercises.created(id: ids.lunge.exercise) == CreatedExercise(
            id: ids.lunge.exercise,
            name: "Slider lunge",
            muscleGroups: [.legs],
            equipment: [ids.sliders],
            isPerSide: true,
            createdAt: at(3),
        ))
        #expect(exercises.exercise(id: "biceps-curl")?.name == "Strict curl")
        #expect(exercises.exercise(id: "plank")?.note == "Ribs down")
        #expect(exercises.exercise(id: "plank")?.name == "Plank")
    }

    private static func expectGarage(_ garage: Workout?, _ ids: StoreWholeFixture) {
        var bench = ExercisePlan(sets: 4, target: .reps(10), weight: Weight(60, .kilograms))
        bench.repsBySet = SetValues(isVariable: true, values: [10, 8, 6, 6])
        bench.weightBySet = SetValues(isVariable: true, values: [60, 65, 70, 70])
        #expect(garage?.name == StoreWholeFixture.garageName)
        let rows = [ids.bench, ids.curl, ids.carry, ids.lunge]
        #expect(garage?.exercises.map(\.id) == rows.map(\.id))
        #expect(garage?.exercises.map(\.exercise.id) == rows.map(\.exercise))
        #expect(garage?.exercises.map(\.exercise.name) == rows.map(\.name))
        #expect(garage?.exercises.map(\.plan) == [
            bench,
            ExercisePlan(sets: 4, target: .reps(12), weight: Weight(25, .pounds)),
            ExercisePlan(
                sets: 3,
                target: .time(seconds: 40),
                weight: Weight(30, .kilograms),
                rest: .byHand(seconds: 45),
            ),
            ExercisePlan(sets: 2, target: .reps(8)),
        ])
        #expect(garage?.exercises.map(\.supersetID) == [ids.superset, ids.superset, nil, nil])
        #expect(garage?.restAfterRound(of: ids.curl.id) == 80)
    }

    /// The test between two people's whole stores and the update past V26.
    @Test("A V26 store holding one of everything opens under today's plan with every value kept")
    func upgradeWholeStore() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let ids = StoreWholeFixture()
        let sessions = ids.sessions()
        try ids.write(sessions, at: url)

        let store = try Self.current(at: url)
        let exercises = try await store.exercises()
        Self.expectExercises(exercises, ids)
        let workouts = try await store.workoutsByRecency(weightUnit: .pounds)
        #expect(workouts.map(\.id) == [ids.shortID, ids.garageID])
        Self.expectGarage(workouts.last, ids)
        var plank = ExercisePlan(sets: 3, target: .time(seconds: 45))
        plank.secondsBySet = SetValues(isVariable: true, values: [45, 40, 30])
        #expect(workouts.first?.name == StoreWholeFixture.shortName)
        #expect(workouts.first?.exercises.map(\.id) == [ids.plank.id])
        #expect(workouts.first?.exercises.map(\.plan) == [plank])
        // Whole sessions: every set's numbers, plan, side, times, and rest, the pause, and Health.
        let finished = try await store.finishedWorkoutSessions()
        #expect(finished == [sessions[0], sessions[1]])
        #expect(try await store.owedToHealth().map(\.id) == [ids.earlierID])
        let week = try await store.weekPlan()
        #expect(week == WeekPlan(
            trainingDays: [2, 4, 6],
            order: [ids.garageID, ids.shortID],
            ordering: .shuffle,
            seed: 11,
            shuffle: WeekPlan.Shuffle(seed: 11, round: 2, roundStart: StoreWholeFixture.at(41)),
        ))
        #expect(try await store.finishes().map(\.workoutID) == [ids.garageID, ids.goneID])
        #expect(try await store.lastNumbers().isEmpty)
        let launch = try await store.launch(weightUnit: .pounds)
        #expect(launch.workout == workouts.first)
        #expect(launch.workoutSession == sessions[2])

        // A second open reads the same.
        let reopened = try Self.current(at: url)
        #expect(try await reopened.exercises() == exercises)
        #expect(try await reopened.workoutsByRecency(weightUnit: .pounds) == workouts)
        #expect(try await reopened.finishedWorkoutSessions() == finished)
        #expect(try await reopened.weekPlan() == week)
        #expect(try await reopened.launch(weightUnit: .pounds) == launch)
    }
}
