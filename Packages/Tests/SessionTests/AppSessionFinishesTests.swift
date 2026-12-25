import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// Launch with a routine reads the finishes alone before its first frame and the whole log
/// after: what is up, its line, and the routine read the same from either, over varied logs.
@Suite("What is up from the finishes alone")
struct AppSessionFinishesTests {
    /// With a row, so it can start.
    private static let workouts = ["Push", "Pull", "Legs", "Arms"].map {
        Workout(
            name: $0,
            exercises: Exercise.builtIn(id: "push-up")
                .map { [WorkoutExercise(exercise: $0, weightUnit: .pounds)] } ?? [],
        )
    }

    private static let now = Date(timeIntervalSinceReferenceDate: 820_000_000)

    /// A store of the four workouts and a log `seed` varies: up to a dozen finishes over the ten
    /// days before now, of workouts in the order or not, some at the same moment, and at times
    /// one still in progress; and a plan over three of them, on some days, by Loop or Shuffle.
    private static func store(seed: UInt64) async throws -> (Store, Routine) {
        var random = Random(seed)
        let store = try Store(modelContainer: WorkoutStoreContainer.make(
            mode: .inMemory,
            schema: Store.schema,
        ))
        for workout in workouts {
            try await store.save(workout, at: now.addingTimeInterval(-30 * 86400))
        }
        var endedAt = now
        for _ in 0 ..< random.next(below: 13) {
            if random.next(below: 4) != 0 {
                endedAt = now.addingTimeInterval(-Double(random.next(below: 240)) * 3600)
            }
            let workout = workouts[random.next(below: workouts.count)]
            try await store.save(WorkoutSession(
                workoutID: workout.id,
                workoutName: workout.name,
                startedAt: endedAt.addingTimeInterval(-3000),
                endedAt: endedAt,
            ))
        }
        if random.next(below: 3) == 0 {
            try await store.save(WorkoutSession(
                workoutID: workouts[0].id,
                workoutName: workouts[0].name,
                startedAt: now.addingTimeInterval(-600),
            ))
        }
        let days = Set((1 ... 7).filter { _ in random.next(below: 2) == 0 })
        let plan = Routine(
            trainingDays: days.isEmpty ? [2] : days,
            order: workouts.prefix(3).map(\.id).shuffled(using: &random),
            seed: UInt64(random.next(below: 1000)),
        )
        let ordering: Routine.Ordering = random.next(below: 2) == 0 ? .loop : .shuffle
        return (store, plan.choosing(ordering, finishes: [], now: now.addingTimeInterval(-86400)))
    }

    private static func session(
        _ store: Store,
        _ plan: Routine,
        on workout: Workout = Workout(),
    ) -> AppSession {
        let session = AppSession(workout: workout, store: store, namer: .muscleGroupsOnly)
        session.now = { now }
        session.setRoutine(plan)
        return session
    }

    @Test(
        "Read alone, the finishes give what is up, its line, and the routine as the whole log does",
        arguments: 0 ..< 24,
    )
    func sameAsLog(seed: UInt64) async throws {
        let (store, plan) = try await Self.store(seed: seed)
        let alone = Self.session(store, plan)
        await alone.refreshFinishes()
        let whole = Self.session(store, plan)
        await whole.refreshLog()
        #expect(alone.log == nil, "the log was read whole")
        #expect(alone.upNext != nil)
        #expect(alone.upNext == whole.upNext)
        #expect(alone.routineOutlook() == whole.routineOutlook())
    }

    @Test("A finish before the whole log is read moves what is up, as one after it does")
    func finishBeforeLog() async throws {
        let (store, plan) = try await Self.store(seed: 3)
        let first = Self.session(store, plan)
        await first.refreshFinishes()
        let up = try #require(Self.workouts.first { $0.id == first.upNext?.workoutID })
        // Launched on the workout up, as launch opens it.
        let alone = Self.session(store, plan, on: up)
        await alone.refreshFinishes()
        alone.start(on: up.id)
        alone.finish()
        #expect(alone.log == nil)
        #expect(alone.upNext?.workoutID != up.id)
        await alone.writesLanded()
        let whole = Self.session(store, plan)
        await whole.refreshLog()
        #expect(alone.upNext == whole.upNext)
        #expect(alone.routineOutlook() == whole.routineOutlook())
        await alone.refreshLog()
        #expect(alone.finishesBeforeLog == nil)
        #expect(alone.routineOutlook() == whole.routineOutlook())
    }

    /// A seeded generator, so each case is the same log every run.
    private struct Random: RandomNumberGenerator {
        private var state: UInt64

        init(_ seed: UInt64) {
            state = seed &+ 0x9E37_79B9_7F4A_7C15
        }

        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state >> 11
        }

        mutating func next(below bound: Int) -> Int {
            Int(next() % UInt64(bound))
        }
    }
}
