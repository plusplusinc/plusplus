import Foundation
import SwiftData
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// Comments on exercises in the store: a log each, kept through a relaunch and apart from the
/// workouts they were written during. A relaunch is a second store over the same container.
@Suite("Workout store, exercise comments")
struct StoreCommentTests: StoreFixture {
    let container: ModelContainer

    init() throws {
        container = try .inMemory()
    }

    private static let benchID = "dumbbell-bench-press"
    private static let long = """
    Neck pain on the last set, so lighter next week and stop two reps short.
    Better with the bench one notch down
    """

    private static func comment(
        _ text: String,
        on id: Exercise.ID = benchID,
        during workoutSessionID: UUID? = nil,
        at seconds: TimeInterval,
    ) -> ExerciseComment {
        ExerciseComment(
            exerciseID: id,
            text: text,
            writtenAt: at(seconds),
            workoutSessionID: workoutSessionID,
        )
    }

    @Test("An exercise's comments are its own, and a relaunch reads them in the order written")
    func roundTrip() async throws {
        let store = relaunch()
        let session = UUID()
        let first = Self.comment("Felt easy at 25", at: 10)
        let second = Self.comment(Self.long, during: session, at: 20)
        let other = Self.comment("Hips dropped", on: "plank", at: 15)
        for comment in [second, other, first] {
            try await store.save(comment)
        }
        #expect(try await relaunch().comments(on: Self.benchID) == [first, second])
        #expect(try await relaunch().comments(on: "plank") == [other])
        #expect(try await relaunch().comments(on: "push-up").isEmpty)
    }

    @Test("A comment sent again, as one whose first save was refused, is stored once")
    func onceOnly() async throws {
        let comment = Self.comment("Felt easy at 25", at: 10)
        try await relaunch().save(comment)
        try await relaunch().save(comment)
        #expect(try await relaunch().comments(on: Self.benchID) == [comment])
    }

    @Test("Deleting a comment deletes it alone, and one not stored is nothing to delete")
    func deleteOne() async throws {
        let store = relaunch()
        let kept = Self.comment("Felt easy at 25", at: 10)
        let deleted = Self.comment("Shoulder pinched", at: 20)
        for comment in [kept, deleted] {
            try await store.save(comment)
        }
        try await store.deleteComment(deleted.id)
        try await store.deleteComment(UUID())
        #expect(try await relaunch().comments(on: Self.benchID) == [kept])
    }

    @Test("Comments written at one instant, or after the clock went back, keep their order")
    func order() async throws {
        let store = relaunch()
        var comments: [ExerciseComment] = []
        let written = [("One", 100.0), ("Two", 100), ("Three", 100), ("Four", 40), ("Five", 200)]
        for (text, at) in written {
            comments = try #require(comments.adding(
                " \(text)\n",
                on: Self.benchID,
                during: nil,
                at: Self.at(at),
            ))
        }
        // Saved newest first, so only the times order them.
        for comment in comments.reversed() {
            try await store.save(comment)
        }
        let read = try await relaunch().comments(on: Self.benchID)
        #expect(read.map(\.text) == written.map(\.0))
        #expect(read == comments)
        #expect(read.last?.writtenAt == Self.at(200))
    }

    @Test("Nothing but spaces is no comment")
    func empty() async throws {
        #expect([ExerciseComment]().adding(" \n ", on: "plank", during: nil, at: Self.at(1)) == nil)
        try await relaunch().save(Self.comment(" \n ", at: 1))
        #expect(try await relaunch().comments(on: Self.benchID).isEmpty)
    }

    @Test("Deleting its workout from Log, discarding one, or deleting the plan keeps a comment")
    func outlivesWorkouts() async throws {
        let store = relaunch()
        let upper = try Workout(name: "Upper", exercises: [.builtIn("Push-up")])
        try await store.save(upper, at: Self.at(1))
        let finished = WorkoutSession(
            workoutID: upper.id,
            workoutName: "Upper",
            startedAt: Self.at(10),
        ).finishing(at: Self.at(30))
        let running = WorkoutSession(
            workoutID: upper.id,
            workoutName: "Upper",
            startedAt: Self.at(40),
        )
        try await store.save(finished)
        try await store.save(running)
        let comments = [
            Self.comment("Left side weak", on: "push-up", during: finished.id, at: 20),
            Self.comment("Better", on: "push-up", during: running.id, at: 50),
        ]
        for comment in comments {
            try await store.save(comment)
        }
        try await store.deleteWorkoutSession(finished.id)
        try await store.discardWorkoutSession(running.id)
        try await store.deleteWorkout(upper.id)
        #expect(try await relaunch().finishedWorkoutSessions().isEmpty)
        #expect(try await relaunch().comments(on: "push-up") == comments)
    }

    @Test("Deleting a created exercise deletes its comments and no other's")
    func deleteExercise() async throws {
        let store = relaunch()
        let fly = CreatedExercise(name: "Cable fly", muscleGroups: [.chest])
        let row = CreatedExercise(name: "Ring row", muscleGroups: [.back])
        try await store.save(fly)
        try await store.save(row)
        let kept = [
            Self.comment("Feet higher", on: row.id, at: 2),
            Self.comment("Felt easy at 25", at: 3),
        ]
        for comment in kept + [Self.comment("Pulley 9", on: fly.id, at: 1)] {
            try await store.save(comment)
        }
        try await store.deleteExercise(fly.id)
        #expect(try await relaunch().comments(on: fly.id).isEmpty)
        #expect(try await relaunch().comments(on: row.id) == [kept[0]])
        #expect(try await relaunch().comments(on: Self.benchID) == [kept[1]])
    }

    @Test("Clear customizations keeps a built-in's comments")
    func clearKeepsComments() async throws {
        let store = relaunch()
        let bench = try #require(Exercise.builtIn(id: Self.benchID))
        var settings = bench.settings
        settings.name = "Flat dumbbell press"
        try await store.save(Customization(of: bench, to: settings))
        let comment = Self.comment("Felt easy at 25", at: 1)
        try await store.save(comment)
        try await store.clearCustomizations(Self.benchID)
        #expect(try await relaunch().comments(on: Self.benchID) == [comment])
    }
}
