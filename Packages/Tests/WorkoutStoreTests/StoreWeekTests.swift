import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// The week plan as stored, and launch with it: the week of `WeekFixture`, a relaunch a second
/// store over the same container.
@Suite("Store week plan")
struct StoreWeekTests {
    typealias Week = WeekFixture

    private let container: ModelContainer
    private let push = Workout(id: Week.push, name: "Push")
    private let pull = Workout(id: Week.pull, name: "Pull")
    private let legs = Workout(id: Week.legs, name: "Legs")

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    /// The three workouts, edited the week before, and the plan.
    private func seed() async throws -> Store {
        let store = relaunch()
        for workout in [push, pull, legs] {
            try await store.save(workout, at: Week.nov(16))
        }
        try await store.save(Week.plan)
        return store
    }

    private func finish(_ workout: Workout, on day: Int, in store: Store) async throws {
        try await store.save(WorkoutSession(
            workoutID: workout.id,
            workoutName: workout.name,
            startedAt: Week.nov(day, 17),
        ).finishing(at: Week.nov(day, 18)))
    }

    private func launch(on day: Int, hour: Int = 9) async throws -> Store.Launch {
        try await relaunch().launch(
            weightUnit: .pounds,
            now: Week.nov(day, hour),
            calendar: Week.calendar,
        )
    }

    @Test("A saved week plan reads back after a relaunch, days and order")
    func roundTrip() async throws {
        _ = try await seed()
        #expect(try await relaunch().weekPlan() == Week.plan)
    }

    @Test("Shuffle and its draw read back after a relaunch, and launch opens its next")
    func shuffleRoundTrip() async throws {
        let store = try await seed()
        try await finish(push, on: 23, in: store)
        var plan = Week.plan
        plan.choose(.shuffle, finishes: [Week.done(Week.push, 23)], now: Week.nov(24, 7))
        try await store.save(plan)
        let read = try await relaunch().weekPlan()
        #expect(read == plan)
        let next = plan.upNext(
            finishes: [Week.done(Week.push, 23)],
            now: Week.nov(24),
            calendar: Week.calendar,
        )
        #expect(try await launch(on: 24).workout?.id == next?.workoutID)
    }

    @Test("A workout deleted leaves Shuffle's order, and the one just done doesn't come next")
    func deleteLeavesShuffle() async throws {
        let store = try await seed()
        var plan = Week.plan
        plan.choose(.shuffle, finishes: [], now: Week.nov(23, 7))
        try await store.save(plan)
        let first = try #require(plan.upNext(
            finishes: [],
            now: Week.nov(23),
            calendar: Week.calendar,
        ))
        let workout = try #require([push, pull, legs].first { $0.id == first.workoutID })
        try await finish(workout, on: 23, in: store)
        let left = plan.order.filter { $0 != first.workoutID }
        try await store.deleteWorkout(left[0])
        // Two are left, so the one not just done is next.
        #expect(try await launch(on: 24).workout?.id == left[1])
    }

    @Test("A workout cleared to nothing and built again keeps its place in the order")
    func clearedAndRebuilt() async throws {
        let store = try await seed()
        try await store.save(Workout(id: push.id, name: ""))
        #expect(try await relaunch().weekPlan().order == Week.plan.order.filter { $0 != push.id })
        try await store.save(push)
        #expect(try await relaunch().weekPlan().order == Week.plan.order)
    }

    @Test("With none saved, the plan is empty, with a seed for its first save")
    func nonePlanned() async throws {
        let plan = try await relaunch().weekPlan()
        #expect(plan.trainingDays.isEmpty && plan.order.isEmpty && plan.shuffle == nil)
        #expect(plan.seed != nil)
    }

    @Test("A plan stored with no seed gets one at its first read, and Shuffle's preview holds")
    func seedHoldsAcrossRelaunch() async throws {
        _ = try await seed()
        // As an older build stored it: no seed.
        let context = ModelContext(container)
        for stored in try context.fetch(FetchDescriptor<StoredWeekPlan>()) {
            stored.shuffleSeed = nil
        }
        try context.save()
        let finishes = [Week.done(Week.push, 23)]
        func shufflePreview(_ store: Store) async throws -> [WeekPlan.Queued] {
            try await store.weekPlan().choosing(.shuffle, finishes: finishes, now: Week.nov(24, 7))
                .schedule(finishes: finishes, now: Week.nov(24), calendar: Week.calendar, count: 7)
        }
        let first = try await shufflePreview(relaunch())
        #expect(try await relaunch().weekPlan().seed != nil)
        #expect(try await shufflePreview(relaunch()) == first)
        #expect(try await relaunch().weekPlan().ordering == .loop)
    }

    @Test("A deleted workout leaves the stored order, the rest closing up")
    func deleteDropsFromOrder() async throws {
        let store = try await seed()
        try await store.deleteWorkout(Week.pull)
        #expect(try await relaunch().weekPlan().order == [Week.push, Week.legs])
    }

    @Test("Launching on the day after a miss opens the missed workout, marked opened")
    func launchAfterMiss() async throws {
        let store = try await seed()
        try await finish(push, on: 23, in: store)
        #expect(try await launch(on: 25).workout?.id == Week.pull)
        let recent = try await relaunch().workoutsByRecency(weightUnit: .pounds)
        #expect(recent.first?.id == Week.pull)
    }

    @Test("Launching on a day you train opens the workout up today")
    func launchOnTime() async throws {
        let store = try await seed()
        try await finish(push, on: 23, in: store)
        try await finish(pull, on: 25, in: store)
        #expect(try await launch(on: 26).workout?.id == Week.legs)
    }

    @Test("After the one up is done, the same day's launch follows today's rule")
    func launchAfterDoingIt() async throws {
        let store = try await seed()
        try await finish(push, on: 23, in: store)
        _ = try await store.openWorkout(Week.pull, weightUnit: .pounds, at: Week.nov(25, 16))
        try await finish(pull, on: 25, in: store)
        #expect(try await launch(on: 25, hour: 20) == .workouts)
    }

    @Test("Another workout opened since the day the one up became up wins the launch")
    func launchAfterOpeningAnother() async throws {
        let store = try await seed()
        try await finish(push, on: 23, in: store)
        _ = try await store.openWorkout(Week.legs, weightUnit: .pounds, at: Week.nov(24, 7))
        #expect(try await launch(on: 25).workout?.id == Week.legs)
    }

    @Test(
        "A row dragged to the top opens at the next launch, the day's launch having opened another",
    )
    func launchAfterDragToTop() async throws {
        let store = try await seed()
        try await finish(push, on: 23, in: store)
        try await finish(pull, on: 25, in: store)
        // The morning's launch opens Legs, up today, and marks it opened.
        #expect(try await launch(on: 26).workout?.id == Week.legs)
        // On Routine, Pull, done last, is dragged to the top.
        var plan = try await store.weekPlan()
        plan.reorder(
            [Week.pull, Week.legs, Week.push],
            finishes: [Week.done(Week.push, 23), Week.done(Week.pull, 25)],
            now: Week.nov(26, 10),
        )
        try await store.save(plan, at: Week.nov(26, 10))
        #expect(try await launch(on: 26, hour: 11).workout?.id == Week.pull)
        // Another opened after the drag wins the launch again.
        _ = try await store.openWorkout(Week.push, weightUnit: .pounds, at: Week.nov(26, 12))
        #expect(try await launch(on: 26, hour: 13).workout?.id == Week.push)
    }

    @Test("A change on Routine that leaves the one up first doesn't take the launch back")
    func launchAfterAddBelow() async throws {
        let store = try await seed()
        try await finish(push, on: 23, in: store)
        try await finish(pull, on: 25, in: store)
        #expect(try await launch(on: 26).workout?.id == Week.legs)
        _ = try await store.openWorkout(Week.push, weightUnit: .pounds, at: Week.nov(26, 10))
        let other = Workout(name: "Unwind")
        try await store.save(other, at: Week.nov(16))
        var plan = try await store.weekPlan()
        plan.add(
            other.id,
            finishes: [Week.done(Week.push, 23), Week.done(Week.pull, 25)],
            now: Week.nov(26, 11),
        )
        try await store.save(plan, at: Week.nov(26, 11))
        #expect(try await launch(on: 26, hour: 12).workout?.id == Week.push)
    }

    @Test(
        "Shuffle turned on, or Loop when it changes what is next, opens its next at launch",
        arguments: [WeekPlan.Ordering.shuffle, .loop],
    )
    func launchAfterTurn(ordering: WeekPlan.Ordering) async throws {
        let store = try await seed()
        try await finish(push, on: 23, in: store)
        try await finish(pull, on: 25, in: store)
        let finishes = [Week.done(Week.push, 23), Week.done(Week.pull, 25)]
        var plan = try await store.weekPlan()
        if ordering == .loop {
            plan.choose(
                .shuffle,
                finishes: finishes,
                now: Week.nov(25, 19),
                calendar: Week.calendar,
            )
            try await store.save(plan, at: Week.nov(25, 19))
        }
        let before = try #require(try await launch(on: 26).workout?.id)
        plan.choose(ordering, finishes: finishes, now: Week.nov(26, 10), calendar: Week.calendar)
        try await store.save(plan, at: Week.nov(26, 10))
        let next = try #require(plan.upNext(
            finishes: finishes,
            now: Week.nov(26, 11),
            calendar: Week.calendar,
        ))
        // The turn changed what is next, which only then could lose the launch to the one before.
        try #require(next.workoutID != before)
        #expect(try await launch(on: 26, hour: 11).workout?.id == next.workoutID)
    }

    @Test("A plan saved after a delete never stores the deleted workout's id")
    func saveAfterDelete() async throws {
        let store = try await seed()
        try await store.deleteWorkout(Week.pull)
        try await store.save(Week.plan)
        let stored = try ModelContext(container).fetch(FetchDescriptor<StoredWeekPlan>())
        #expect(stored.map(\.workoutOrder) == [
            [Week.push, Week.legs].map(\.uuidString).joined(separator: ","),
        ])
    }

    @Test("A plan never done launches the first in it on a day you train")
    func neverDone() async throws {
        _ = try await seed()
        #expect(try await launch(on: 23).workout?.id == Week.push)
    }

    @Test("A workout done that is not in the order leaves launch to the plan")
    func doneOutsideOrder() async throws {
        let store = try await seed()
        let other = Workout(name: "Unwind")
        try await store.save(other, at: Week.nov(16))
        try await finish(push, on: 23, in: store)
        try await finish(other, on: 24, in: store)
        #expect(try await launch(on: 25).workout?.id == Week.pull)
    }

    @Test("With no days chosen, launch keeps today's rule")
    func launchWithNoDays() async throws {
        let store = try await seed()
        try await store.save(WeekPlan(order: Week.plan.order))
        _ = try await store.openWorkout(Week.legs, weightUnit: .pounds, at: Week.nov(20))
        #expect(try await launch(on: 25).workout?.id == Week.legs)
    }
}
