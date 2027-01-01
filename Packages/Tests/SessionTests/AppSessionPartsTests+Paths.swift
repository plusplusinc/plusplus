import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// A workout swapped partway through a Remove, a timed set's count, and an exercise renamed or
/// deleted: each set stays the one it was, under the exercise it was done as.
extension AppSessionPartsTests {
    private static func newRow(_ id: String, sets: Int) throws -> WorkoutExercise {
        var row = try WorkoutExercise(
            exercise: #require(Exercise.builtIn(id: id)),
            weightUnit: .pounds,
        )
        row.plan.sets = sets
        return row
    }

    /// Each exercise as Log lists it, with its sets by the saved row's rounds.
    private static func log(_ session: AppSession) throws -> [String] {
        try #require(session.finished?.workoutSession).loggedExercises(in: session.exercises)
            .map { item in
                "\(item.name) \(item.rounds.map { "\($0.round)" }.joined(separator: ","))"
            }
    }

    /// Each row as the screen shows it, with the sets it has.
    private static func rows(_ session: AppSession) -> [String] {
        (session.parts?.shown.workout.exercises ?? [])
            .map { "\($0.exercise.name) \($0.plan.sets)" }
    }

    private func swap(
        _ row: WorkoutExercise.ID,
        for next: WorkoutExercise,
        in session: AppSession,
        at seconds: Double,
    ) {
        var edited = session.current
        edited.swap(row, for: next, in: session.exercises.equipment)
        session.send(.edited(edited), at: Self.at(seconds))
    }

    @Test(
        "Removed while shown in parts, its sets done stay for Log, as the exercises they were",
        arguments: zip(Case.allCases, [
            ["Push-up 1", "Pull-up 1"],
            ["Push-up 1,2", "Pull-up 1"],
            ["Push-up 1", "Incline push-up 2"],
        ]),
    )
    func removes(swapped: Case, log: [String]) throws {
        let session = try session(swapped)
        let before = try #require(session.workoutSession?.sets)
        var edited = session.current
        edited.remove(edited.exercises[swapped.current.row].id)
        session.send(.edited(edited), at: Self.at(200))
        #expect(session.workoutSession?.sets.map(\.id) == before.map(\.id))
        #expect(session.workoutSession?.sets.map(\.exerciseID) == before.map(\.exerciseID))
        #expect(session.parts?.isSplit == false)

        session.finish(at: Self.at(210))
        #expect(try Self.log(session) == log)
    }

    @Test("A timed exercise done a side at a time, swapped in, counts and logs in the row's round")
    func countsASwappedInSide() throws {
        let push = try Self.newRow("push-up", sets: 3)
        let workout = try Workout(name: "Upper", exercises: [push, Self.newRow("plank", sets: 2)])
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        session.start(on: workout.id, at: Self.at(0))
        try session.log(#require(session.parts?.shown.currentSet), at: Self.at(10))
        try swap(push.id, for: Self.newRow("side-plank", sets: 3), in: session, at: 20)
        #expect(Self.rows(session) == ["Push-up 1", "Side plank 2", "Plank 2"])

        // Its count is the workout's own set's, shown as the part's first.
        session.beginCount(at: Self.at(200))
        let left = PlannedSet(row: push.id, round: 2, side: .left)
        #expect(session.workoutSession?.count?.set == left)
        #expect(session.parts?.shown.setCount?.set == PlannedSet(
            row: push.id,
            round: 1,
            side: .left,
        ))
        // Run out while away, each side is logged where it was counted.
        session.catchUp(at: Self.at(300))
        #expect(session.workoutSession?.sets.last?.planned == left)
        session.catchUp(at: Self.at(400))
        let sets = try #require(session.workoutSession?.sets)
        #expect(sets.map(\.planned) == [
            PlannedSet(row: push.id, round: 1, side: nil), left,
            PlannedSet(row: push.id, round: 2, side: .right),
        ])
        #expect(sets.map(\.exerciseID) == ["push-up", "side-plank", "side-plank"])
        let shown = try #require(session.parts?.shown)
        let progress = shown.workout.exercises.map {
            shown.workout.progress(of: $0.id, logged: shown.workoutSession.sets).done
        }
        #expect(progress == [1, 1, 0])
    }

    @Test("Renamed, then deleted, an exercise swapped out partway keeps its set, by its name then")
    func keepsAnExerciseDeletedSince() async throws {
        let store = try Store(modelContainer: .inMemory())
        let created = CreatedExercise(name: "Depth pushup", muscleGroups: [.chest])
        try await store.save(created)
        var depth = WorkoutExercise(exercise: Exercise(created: created), weightUnit: .pounds)
        depth.plan.sets = 3
        let workout = try Workout(name: "Upper", exercises: [depth, Self.newRow("plank", sets: 2)])
        let session = try await AppSession(
            workout: workout,
            exercises: store.exercises(),
            store: store,
            namer: .muscleGroupsOnly,
        )
        session.start(on: workout.id, at: Self.at(0))
        try session.log(#require(session.parts?.shown.currentSet), at: Self.at(10))
        try swap(depth.id, for: Self.newRow("push-up", sets: 3), in: session, at: 20)
        let split = ["Depth pushup 1", "Push-up 2", "Plank 2"]
        #expect(Self.rows(session) == split)

        var renamed = created
        renamed.name = "Deep push-up"
        await session.customize(created.id, to: renamed.settings, weightUnit: .pounds)
        #expect(Self.rows(session) == split)
        await session.deleteExercise(created.id, weightUnit: .pounds)
        #expect(Self.rows(session) == split)

        // The next set is still the row's second, and the new exercise's.
        try session.log(#require(session.parts?.shown.currentSet), at: Self.at(700))
        let sets = try #require(session.workoutSession?.sets)
        #expect(sets.map(\.round) == [1, 2])
        #expect(sets.map(\.exerciseID) == [created.id, "push-up"])
        session.finish(at: Self.at(710))
        #expect(try Self.log(session) == ["Depth pushup 1", "Push-up 2"])
    }

    @Test("Deleted, an exercise swapped in partway takes its row, and both exercises' sets stay")
    func keepsSetsOfAnExerciseSwappedInAndDeleted() async throws {
        let store = try Store(modelContainer: .inMemory())
        let created = CreatedExercise(name: "Depth pushup", muscleGroups: [.chest])
        try await store.save(created)
        var depth = WorkoutExercise(exercise: Exercise(created: created), weightUnit: .pounds)
        depth.plan.sets = 3
        let push = try Self.newRow("push-up", sets: 3)
        // Not a timed one: its count would begin as the row before it goes.
        let workout = try Workout(name: "Upper", exercises: [push, Self.newRow("pull-up", sets: 2)])
        let session = try await AppSession(
            workout: workout,
            exercises: store.exercises(),
            store: store,
            namer: .muscleGroupsOnly,
        )
        session.start(on: workout.id, at: Self.at(0))
        try session.log(#require(session.parts?.shown.currentSet), at: Self.at(10))
        swap(push.id, for: depth, in: session, at: 20)
        try session.log(#require(session.parts?.shown.currentSet), at: Self.at(30))
        #expect(Self.rows(session) == ["Push-up 1", "Depth pushup 2", "Pull-up 2"])

        await session.deleteExercise(created.id, weightUnit: .pounds)
        #expect(Self.rows(session) == ["Pull-up 2"])
        #expect(session.workoutSession?.sets.map(\.exerciseID) == ["push-up", created.id])
        session.finish(at: Self.at(700))
        #expect(try Self.log(session) == ["Push-up 1", "Depth pushup 2"])
    }
}
