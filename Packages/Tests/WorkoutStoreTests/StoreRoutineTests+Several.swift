import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// A routine of two subroutines as stored: `RoutineFixture`'s week at 6:00 PM, and a run every
/// weekday at 7:00 AM.
extension StoreRoutineTests {
    private static let run = Workout(name: "Run")

    private static let evening = {
        var evening = Week.plan
        evening.times = WorkoutTimes(.constant, usual: 1080)
        return evening
    }()

    private static let morning = Subroutine(
        name: "Before the kids are up",
        trainingDays: Set(2 ... 6),
        order: [run.id],
        seed: 9,
        times: WorkoutTimes(.constant, usual: 420),
    )

    private func seedBoth() async throws -> Store {
        let store = try await seed()
        try await store.save(Self.run, at: Week.nov(16))
        try await store.save(Routine([Self.evening, Self.morning]), at: Week.nov(17))
        return store
    }

    private func rows() throws -> [StoredWeekPlan] {
        try ModelContext(container).fetch(FetchDescriptor<StoredWeekPlan>())
    }

    @Test("Two subroutines read back after a relaunch, in the order last saved")
    func twoReadBack() async throws {
        let store = try await seedBoth()
        #expect(try await relaunch().routine() == Routine([Self.evening, Self.morning]))
        try await store.save(Routine([Self.morning, Self.evening]))
        #expect(try await relaunch().routine() == Routine([Self.morning, Self.evening]))
    }

    @Test("A subroutine removed is gone from the store, and the other's row is as it was")
    func removedIsGone() async throws {
        let store = try await seedBoth()
        try await store.save(Routine([Self.evening]), at: Week.nov(18))
        let kept = try rows()
        #expect(kept.map(\.id) == [Self.evening.id])
        #expect(kept.map(\.subroutine) == [Self.evening])
        #expect(kept.map(\.editedAt) == [Week.nov(17)])
    }

    @Test("Launch opens the earlier of two up today, then, that one done, the other")
    func launchOpensEarlier() async throws {
        let store = try await seedBoth()
        #expect(try await launch(on: 24, hour: 6).workout?.id == Self.run.id)
        try await store.save(WorkoutSession(
            workoutID: Self.run.id,
            workoutName: Self.run.name,
            startedAt: Week.nov(24, 7),
        ).finishing(at: Week.nov(24, 8)))
        #expect(try await launch(on: 24).workout?.id == Week.push)
    }

    @Test("A finish stored for one subroutine reads back so, alone or in the log")
    func finishReadsBack() async throws {
        let store = try await seedBoth()
        var ran = WorkoutSession(
            workoutID: Self.run.id,
            workoutName: Self.run.name,
            startedAt: Week.nov(24, 7),
        ).finishing(at: Week.nov(24, 8))
        ran.subroutineID = Self.morning.id
        try await store.save(ran)
        #expect(try await relaunch().finishes().map(\.subroutineID) == [Self.morning.id])
        let log = try await WorkoutLog(workoutSessions: relaunch().finishedWorkoutSessions())
        #expect(log.finishes.map(\.subroutineID) == [Self.morning.id])
    }

    @Test("A deleted workout leaves every subroutine's stored order")
    func deleteLeavesEach() async throws {
        let store = try await seedBoth()
        var morning = Self.morning
        morning.add(Week.pull)
        try await store.save(Routine([Self.evening, morning]))
        try await store.deleteWorkout(Week.pull)
        #expect(try rows().allSatisfy { !$0.workoutOrder.contains(Week.pull.uuidString) })
        #expect(try await relaunch().routine().subroutines.map(\.order)
            == [[Week.push, Week.legs], [Self.run.id]])
    }
}
