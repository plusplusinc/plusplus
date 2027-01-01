import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// Comments on exercises through the session: each shows as it is sent and reaches the store, one
/// the store refuses included. A relaunch is a second store over the same container.
@Suite("Workout session, exercise comments")
struct AppSessionCommentTests {
    let fixture: RetryFixture
    private static let bench = "barbell-bench-press"

    init() async throws {
        fixture = try await RetryFixture()
    }

    private func stored(on id: Exercise.ID = bench) async throws -> [ExerciseComment] {
        try await fixture.relaunch().comments(on: id)
    }

    @Test("A comment shows as it is sent, trimmed, its draft gone, and is stored")
    func showsAtOnce() async throws {
        let session = try await fixture.launched()
        session.commentDrafts = [Self.bench: "Felt easy at 25 ", "plank": "Hips"]
        session.comment("Felt easy at 25 ", on: Self.bench)
        #expect(session.comments[Self.bench]?.map(\.text) == ["Felt easy at 25"])
        #expect(session.commentDrafts == ["plank": "Hips"])
        session.comment("Shoulder pinched", on: Self.bench)
        session.comment(" \n", on: Self.bench)
        await session.writesLanded()
        #expect(try await stored().map(\.text) == ["Felt easy at 25", "Shoulder pinched"])
        #expect(try await stored() == session.comments[Self.bench])
    }

    @Test("A comment keeps the workout in progress as it is written, and none with none running")
    func workoutInProgress() async throws {
        let session = try await fixture.launched()
        session.comment("Before", on: Self.bench)
        session.start(on: fixture.upper.id)
        let running = try #require(session.workoutSession?.id)
        session.comment("During", on: Self.bench)
        // On an exercise the workout doesn't have, and with no set logged.
        session.comment("During", on: "plank")
        session.finish()
        session.comment("After", on: Self.bench)
        await session.writesLanded()
        #expect(try await stored().map(\.workoutSessionID) == [nil, running, nil])
        #expect(try await stored(on: "plank").map(\.workoutSessionID) == [running])
    }

    @Test("Written in a finished workout, a comment keeps that one's id, with another in progress")
    func finishedWorkout() async throws {
        let session = try await fixture.launched()
        session.start(on: fixture.upper.id)
        let finished = try #require(session.workoutSession?.id)
        session.logNext()
        session.finish()
        session.start(on: fixture.upper.id)
        #expect(session.workoutSession?.id != finished)
        session.comment("30 went up fine", on: Self.bench, in: finished)
        await session.writesLanded()
        #expect(try await stored().map(\.workoutSessionID) == [finished])
    }

    @Test("A deleted comment goes at once, alone, and stays gone from the store and later reads")
    func deletes() async throws {
        let session = try await fixture.launched()
        session.comment("Felt easy at 25", on: Self.bench)
        session.comment("Shoulder pinched", on: Self.bench)
        await session.writesLanded()
        let newest = try #require(session.comments[Self.bench]?.last?.id)
        await fixture.refuse("StoredExerciseComment")
        session.deleteComment(newest, on: Self.bench)
        #expect(session.comments[Self.bench]?.map(\.text) == ["Felt easy at 25"])
        // Read from a store that still has it.
        await session.writesTried()
        #expect(try await stored().count == 2)
        await session.readComments(on: Self.bench)
        #expect(session.comments[Self.bench]?.map(\.text) == ["Felt easy at 25"])
        await fixture.allow()
        await session.landWritesForLeaving()
        #expect(try await stored().map(\.text) == ["Felt easy at 25"])
    }

    @Test("Deleted while its save waits, or before it is made, a comment never lands")
    func deletedBeforeItLands() async throws {
        let session = try await fixture.launched()
        await fixture.refuse("StoredExerciseComment")
        session.comment("Felt easy at 25", on: Self.bench)
        session.comment("Shoulder pinched", on: Self.bench)
        await session.writesTried()
        let first = try #require(session.comments[Self.bench]?.first?.id)
        session.deleteComment(first, on: Self.bench)
        await fixture.allow()
        session.comment("Sent and deleted at once", on: Self.bench)
        let newest = try #require(session.comments[Self.bench]?.last?.id)
        session.deleteComment(newest, on: Self.bench)
        await session.landWritesForLeaving()
        #expect(session.writes.waiting.isEmpty)
        #expect(try await stored().map(\.text) == ["Shoulder pinched"])
    }

    @Test("Opening an exercise's sheet reads its comments, and a new one goes after them")
    func readsOnOpening() async throws {
        let old = ExerciseComment(
            exerciseID: Self.bench,
            text: "Felt easy at 25",
            // Later than now, as if the clock has gone back since.
            writtenAt: Date.now.addingTimeInterval(600),
        )
        try await fixture.store.save(old)
        let session = try await fixture.launched()
        #expect(session.comments.isEmpty)
        let row = try #require(fixture.upper.exercises.first?.id)
        session.openRowSheet(RowSheet(id: row))
        #expect(await eventually { session.comments[Self.bench] == [old] })
        session.comment("Shoulder pinched", on: Self.bench)
        await session.writesLanded()
        #expect(try await stored().map(\.text) == ["Felt easy at 25", "Shoulder pinched"])
    }

    @Test("Comments the store refuses show, last through a read, and all land once it takes them")
    func refused() async throws {
        let session = try await fixture.launched()
        await fixture.refuse("StoredExerciseComment")
        session.comment("Felt easy at 25", on: Self.bench)
        session.comment("Shoulder pinched", on: Self.bench)
        await session.writesTried()
        await session.readComments(on: Self.bench)
        #expect(session.comments[Self.bench]?.map(\.text) == [
            "Felt easy at 25",
            "Shoulder pinched",
        ])
        #expect(try await stored().isEmpty)
        await fixture.allow()
        await session.landWritesForLeaving()
        #expect(try await stored() == session.comments[Self.bench])
        #expect(session.writes.waiting.isEmpty)
    }

    @Test("After a relaunch, Delete's question names the comments once they are read, if any")
    func deleteQuestion() async throws {
        let before = try await fixture.launched()
        let created = await before.create(
            CreatedExercise(name: "Ring row with rotation", muscleGroups: [.back]),
        )
        before.comment("Feet higher", on: created.id)
        await before.writesLanded()
        let session = try await fixture.launched()
        await session.readComments(on: created.id)
        #expect(session.deleteQuestion(for: created.id).contains("comments"))
        let comment = try #require(session.comments[created.id]?.first)
        session.deleteComment(comment.id, on: created.id)
        #expect(!session.deleteQuestion(for: created.id).contains("comments"))
    }

    @Test("A refused comment goes with its exercise, deleted since, and never lands after it")
    func refusedThenDeleted() async throws {
        let session = try await fixture.launched()
        let created = await session.create(
            CreatedExercise(name: "Ring row with rotation", muscleGroups: [.back]),
        )
        await fixture.refuse("StoredExerciseComment")
        session.comment("Feet higher", on: created.id)
        session.comment("Felt easy at 25", on: Self.bench)
        await session.writesTried()
        await session.deleteExercise(created.id, weightUnit: .pounds)
        #expect(session.comments[created.id] == nil)
        await fixture.allow()
        await session.landWritesForLeaving()
        #expect(session.writes.waiting.isEmpty)
        #expect(try await stored(on: created.id).isEmpty)
        #expect(try await stored().map(\.text) == ["Felt easy at 25"])
    }
}
