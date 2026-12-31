import Foundation
import Testing
@testable import WorkoutRules

/// The two reads that write on the way, each refused: the read still returns, since its write is
/// logged, not thrown, a read right after finds nothing of the write, and the next save, of
/// something else, lands only that.
extension StoreFailedWriteTests {
    private typealias Week = RoutineFixture

    @Test("A seed that fails to save is given again at the next read, and never stored")
    func seedRoutine() async throws {
        let store = relaunch()
        // As an older build stored it: no seed.
        try await store.save(Subroutine(trainingDays: [2, 4]), at: Self.at(1))
        try refuseSaves()
        let first = try #require(try await store.routine().first.seed)
        // Kept pending, the first seed would be read back here.
        let second = try #require(try await store.routine().first.seed)
        #expect(second != first)
        let relaunched = try await saveSomethingElse(through: store, at: 2)
        let stored = try #require(try await relaunched.routine().first.seed)
        #expect(stored != first && stored != second)
        #expect(try await relaunch().routine().first.seed == stored)
    }

    @Test("A launch whose opened mark fails to save still opens the workout up, unmarked")
    func launchOnWorkoutUp() async throws {
        let store = relaunch()
        let workouts = [(Week.push, "Push", 14), (Week.pull, "Pull", 15), (Week.legs, "Legs", 16)]
        for (id, name, day) in workouts {
            try await store.save(Workout(id: id, name: name), at: Week.nov(day))
        }
        try await store.save(Week.plan)
        try await store.save(WorkoutSession(
            workoutID: Week.push,
            workoutName: "Push",
            startedAt: Week.nov(23, 17),
        ).finishing(at: Week.nov(23, 18)))
        try refuseSaves()
        let launch = try await store.launch(
            weightUnit: .pounds,
            now: Week.nov(25),
            calendar: Week.calendar,
        )
        #expect(launch.workout?.id == Week.pull)
        // Marked opened, Pull would list first.
        #expect(try await store.workoutsByRecency(weightUnit: .pounds).map(\.name) == [
            "Legs", "Pull", "Push",
        ])
        let relaunched = try await saveSomethingElse(through: store, at: 1)
        #expect(try await relaunched.workoutsByRecency(weightUnit: .pounds).map(\.name) == [
            "Legs", "Pull", "Push", "Lower",
        ])
    }
}
