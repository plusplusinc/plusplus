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
