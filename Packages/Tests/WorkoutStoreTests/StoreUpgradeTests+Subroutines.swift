import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// The app's plan as it was before a routine held several subroutines, ending at V32.
private enum PlanToV32: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        Array(StoreMigrationPlan.schemas.prefix(32))
    }

    static var stages: [MigrationStage] {
        Array(StoreMigrationPlan.stages.prefix(31))
    }
}

extension StoreUpgradeTests {
    @Test(
        "A V32 store's routine opens as one subroutine, as it was and with the same up, then two",
        arguments: [Subroutine.Ordering.loop, .shuffle],
    )
    func upgradeBeforeSubroutines(ordering: Subroutine.Ordering) async throws {
        let url = try StoreFile.newURL()
        defer { StoreFile.remove(url) }
        let ids = StoreWholeFixture()
        let sessions = ids.sessions()
        try ids.write(sessions, at: url)
        let rowID = try Self.writeV32(ordering, carrying: ids.shortID, at: url)
        let written = Self.written(ordering, id: rowID, ids)

        let store = try Self.current(at: url)
        let routine = try await store.routine()
        #expect(routine.subroutines == [written])
        #expect(try await store.finishedWorkoutSessions() == [sessions[0], sessions[1]])
        #expect(try await store.launch(weightUnit: .pounds).workoutSession == sessions[2])
        try Self.expectNoSubroutineCounted(at: url)

        try await Self.expectSameUp(store, as: written, once: ids.runningID)

        // And it keeps a second subroutine and a name, through a second open.
        var named = written
        named.name = "Strength, evenings"
        let second = Subroutine(trainingDays: [2, 3], order: [ids.garageID], seed: 5)
        try await store.save(Routine([named, second]))
        #expect(try await Self.current(at: url).routine() == Routine([named, second]))
    }

    /// The routine `writeV32(_:carrying:at:)` leaves, as the build before read it.
    private static func written(
        _ ordering: Subroutine.Ordering,
        id: UUID,
        _ ids: StoreWholeFixture,
    ) -> Subroutine {
        Subroutine(
            id: id,
            name: "",
            trainingDays: [2, 4, 6],
            order: [ids.garageID, ids.shortID],
            ordering: ordering,
            seed: 11,
            shuffle: Subroutine.Shuffle(
                seed: 11,
                round: 2,
                roundStart: StoreWholeFixture.at(41),
                carried: [ids.shortID],
            ),
            times: WorkoutTimes(.variable, usual: 1080, byDay: [4: 420]),
        )
    }

    /// Takes the store at `url` to V32, as the build before subroutines left it, and writes what
    /// V26's plan had none of: its times, and the rest of Shuffle's pass. Returns the plan's row's
    /// id.
    private static func writeV32(
        _ ordering: Subroutine.Ordering,
        carrying carried: UUID,
        at url: URL,
    ) throws -> UUID {
        let context = try ModelContext(StoreRenameFixture.open(at: url, plan: PlanToV32.self))
        let plans = try context.fetch(FetchDescriptor<StoreSchemaV31.StoredWeekPlan>())
        let plan = try #require(plans.count == 1 ? plans[0] : nil)
        plan.ordering = ordering.rawValue
        plan.shuffleCarried = carried.uuidString
        (plan.usualTime, plan.dayTimes, plan.timeChoice) = (1080, "4:420", "variable")
        try context.save()
        return plan.id
    }

    private static func expectNoSubroutineCounted(at url: URL) throws {
        let context = try ModelContext(StoreFile.openCurrent(at: url))
        let sessions = try context.fetch(FetchDescriptor<StoredWorkoutSession>())
        #expect(sessions.count == 3)
        #expect(sessions.allSatisfy { $0.subroutineID == nil })
    }

    /// Expects launch, once the workout in progress is discarded, and the two weeks coming to be
    /// what `plan` alone has from the same finishes, on a day you train and on one you don't.
    private static func expectSameUp(
        _ store: Store,
        as plan: Subroutine,
        once running: WorkoutSession.ID,
    ) async throws {
        try await store.discardWorkoutSession(running)
        let finishes = try await store.finishes()
        #expect(finishes.count == 2)
        let calendar = RoutineFixture.calendar
        for day in [2.0, 3] {
            let now = StoreWholeFixture.at(day * 86400)
            let upNext = plan.upNext(finishes: finishes, now: now, calendar: calendar)
            let up = try #require(upNext)
            let launch = try await store.launch(weightUnit: .pounds, now: now, calendar: calendar)
            #expect(launch.workout?.id == up.workoutID)
            let coming = plan.upcoming(
                finishes: finishes,
                now: now,
                calendar: calendar,
                minutes: { _ in 0 },
                name: { _ in "" },
            )
            #expect(coming.count == 6)
            #expect(try await store.routine().upcoming(
                finishes: finishes,
                now: now,
                calendar: calendar,
                minutes: { _ in 0 },
                name: { _ in "" },
            ) == coming)
        }
    }
}
