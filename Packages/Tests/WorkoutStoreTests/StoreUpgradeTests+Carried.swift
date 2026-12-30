import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

extension StoreUpgradeTests {
    /// Five workouts in the order, and a sixth saved beside them.
    private static let carriedIDs = (1 ... 6).compactMap {
        UUID(uuidString: "00000000-0000-0000-0000-00000000000\($0)")
    }

    /// The 1st, 4th, 2nd, 4th again, and 5th done, Nov 23 to 26, after Shuffle was turned on.
    private static let carriedFinishes = [3, 0, 3, 4].enumerated().map {
        RoutineFixture.done(carriedIDs[$1], 23 + $0)
    }

    /// A store in V26's shape with a plan on Shuffle, as the build before V27 saves one: seed 7,
    /// its first draw, turned on Nov 23 at 6. Its first workout has a row whose sets differ.
    private static func writeV26(at url: URL) throws {
        let schema = Schema(versionedSchema: StoreSchemaV26.self)
        let old = try StoreFile.open(schema, at: url)
        let context = ModelContext(old)
        let row = StoreSchemaV26.StoredWorkoutExercise(
            id: UUID(),
            exerciseID: "push-up",
            position: 0,
        )
        row.sets = 3
        row.reps = 10
        row.setReps = [12, 10, 8]
        row.isRepsVariable = true
        context.insert(row)
        for (index, id) in carriedIDs.enumerated() {
            let workout = StoreSchemaV26.StoredWorkout(id: id)
            workout.name = "Workout \(index)"
            workout.editedAt = Date(timeIntervalSinceReferenceDate: 1)
            context.insert(workout)
            if index == 0 {
                row.workout = workout
            }
        }
        let plan = StoreSchemaV20.StoredWeekPlan(id: UUID())
        plan.trainingDays = "1,2,3,4,5,6,7"
        plan.workoutOrder = carriedIDs.prefix(5).map(\.uuidString).joined(separator: ",")
        plan.editedAt = RoutineFixture.nov(23, 6)
        plan.ordering = "shuffle"
        plan.shuffleSeed = 7
        plan.shuffleRound = 1
        plan.shuffleRoundStart = RoutineFixture.nov(23, 6)
        context.insert(plan)
        try context.save()
    }

    @Test("A V26 store's Shuffle opens under V27 carrying nothing, its schedule as before")
    func upgradeBeforeCarried() async throws {
        let url = try StoreFile.newURL()
        defer { StoreFile.remove(url) }
        try Self.writeV26(at: url)

        let store = try Self.current(at: url)
        let plan = try await store.routine().first
        let ids = Self.carriedIDs
        #expect(plan == Subroutine(
            id: plan.id,
            trainingDays: Set(1 ... 7),
            order: Array(ids.prefix(5)),
            ordering: .shuffle,
            seed: 7,
            shuffle: Subroutine.Shuffle(
                seed: 7,
                round: 1,
                roundStart: RoutineFixture.nov(23, 6),
            ),
        ))
        let first = try await store.workout(ids[0], weightUnit: .pounds)
        #expect(first?.exercises.first?.plan.repsBySet == SetValues(
            isVariable: true,
            values: [12, 10, 8],
        ))
        // The schedule the build before V27 showed for this plan, read off it at 3d892049.
        let shown = plan.queue(
            finishes: Self.carriedFinishes,
            now: RoutineFixture.nov(27),
            calendar: RoutineFixture.calendar,
            count: 12,
        ).map(\.workoutID)
        #expect(shown == [1, 2, 4, 0, 3, 2, 1, 0, 1, 2, 3, 4].map { ids[$0] })

        // An add carries the pass, and the carry holds through a relaunch.
        var added = plan
        added.add(ids[5], finishes: Self.carriedFinishes, now: RoutineFixture.nov(27, 7))
        #expect(added.shuffle?.carried != nil)
        try await store.save(added)
        #expect(try await Self.current(at: url).routine().first == added)
    }
}
