import Foundation
import Testing
import WorkoutStore

/// A workout moved from one subroutine into another: Push, Pull, and Legs in the evenings, runs
/// in the mornings.
@Suite("A workout moved between subroutines")
struct RoutineMoveTests {
    private typealias Week = RoutineFixture

    private static let easy = UUID()
    private static let long = UUID()
    private static let evening = Week.plan
    private static let morning = Subroutine(
        trainingDays: Set(2 ... 6),
        order: [easy, long],
        seed: 2,
    )
    private static let routine = Routine([evening, morning])

    private func rows(
        of id: Subroutine.ID,
        in routine: Routine,
        after finishes: [WorkoutFinish] = [],
        on day: Int = 24,
    ) -> [UUID] {
        routine[id]?.rows(finishes: finishes, now: Week.nov(day), calendar: Week.calendar) ?? []
    }

    /// `workout` moved from the evenings into the mornings on Nov 24.
    private func moved(
        _ workout: UUID = Week.pull,
        droppedAs rows: [UUID]? = nil,
        after finishes: [WorkoutFinish] = [],
    ) -> Routine {
        var routine = Self.routine
        routine.move(
            workout,
            from: Self.evening.id,
            to: Self.morning.id,
            droppedAs: rows,
            finishes: finishes,
            now: Week.nov(24),
            calendar: Week.calendar,
        )
        return routine
    }

    /// The runs with Pull dropped at each place among them.
    private static let drops = [
        [Week.pull, easy, long],
        [easy, Week.pull, long],
        [easy, long, Week.pull],
    ]

    @Test(
        "Dropped at a place, it is there, the row on top next, and gone from the first",
        arguments: drops,
    )
    func lands(_ dropped: [UUID]) {
        // One of the runs', and one of its own from before a finish named its subroutine.
        let logs = [
            [],
            [Week.done(Self.long, 20, for: Self.morning.id)],
            [Week.done(Week.pull, 23)],
        ]
        for finishes in logs {
            let routine = moved(droppedAs: dropped, after: finishes)
            #expect(rows(of: Self.morning.id, in: routine, after: finishes) == dropped)
            #expect(routine[Self.evening.id]?.order.contains(Week.pull) == false)
            #expect(routine[Self.morning.id]?.order.count == 3)
        }
    }

    @Test("Dropped on top it is next only until a workout is finished")
    func topUntilFinished() {
        let routine = moved(droppedAs: Self.drops[0])
        let finishes = [Week.done(Week.pull, 24, for: Self.morning.id)]
        #expect(rows(of: Self.morning.id, in: routine, after: finishes, on: 25)
            == [Self.easy, Self.long, Week.pull])
    }

    @Test("With no place given, it goes last, the rest as they showed")
    func noPlace() {
        #expect(rows(of: Self.morning.id, in: moved()) == [Self.easy, Self.long, Week.pull])
    }

    @Test("The first keeps its rows less the one moved, the one on top next")
    func source() {
        // Push done: Pull is on top, then Legs, then Push.
        let finishes = [Week.done(Week.push, 23, for: Self.evening.id)]
        for (workout, left) in [
            (Week.pull, [Week.legs, Week.push]),
            (Week.legs, [Week.pull, Week.push]),
            (Week.push, [Week.pull, Week.legs]),
        ] {
            let routine = moved(workout, after: finishes)
            #expect(rows(of: Self.evening.id, in: routine, after: finishes) == left)
        }
    }

    @Test("One that has it refuses it; with Shuffle chosen and three with it, it is dealt a place")
    func taking() {
        #expect(Self.morning.taking(Self.easy) == .refused)
        #expect(Self.morning.taking(Week.pull) == .placed)
        #expect(Subroutine(seed: 1).taking(Week.pull) == .placed)
        let shuffled = Subroutine(order: [Self.easy, Self.long], ordering: .shuffle, seed: 1)
        #expect(shuffled.taking(Week.pull) == .shuffled)
        #expect(shuffled.taking(Self.easy) == .refused)
        let one = Subroutine(order: [Self.easy], ordering: .shuffle, seed: 1)
        #expect(one.taking(Week.pull) == .placed)
    }

    @Test("It can go to every other that lacks it, in the cards' order")
    func destinations() {
        let empty = Subroutine(seed: 3)
        var shared = Subroutine(seed: 4)
        shared.add(Week.pull)
        let routine = Routine([empty, Self.evening, shared, Self.morning])
        #expect(routine.destinations(for: Week.pull, from: Self.evening.id)
            == [empty.id, Self.morning.id])
        #expect(routine.destinations(for: Week.push, from: Self.evening.id)
            == [empty.id, shared.id, Self.morning.id])
        #expect(Routine([Self.evening]).destinations(for: Week.pull, from: Self.evening.id)
            .isEmpty)
    }

    @Test("A hold moves two or more with Shuffle off, and one alone only beside another")
    func rowsMove() {
        for (count, alone, beside) in [(0, false, false), (1, false, true), (2, true, true)] {
            #expect(Self.morning.rowsMove(showing: count, besideOthers: false) == alone)
            #expect(Self.morning.rowsMove(showing: count, besideOthers: true) == beside)
        }
        let shuffled = Subroutine(order: [UUID(), UUID(), UUID()], ordering: .shuffle, seed: 1)
        #expect(!shuffled.rowsMove(showing: 3, besideOthers: true))
    }

    @Test("Nothing changes where the second has it, the first doesn't, or either is no other")
    func refused() {
        var shared = Self.morning
        shared.add(Week.pull)
        let routine = Routine([Self.evening, shared])
        for (workout, source, target) in [
            (Week.pull, Self.evening.id, shared.id),
            (Self.easy, Self.evening.id, shared.id),
            (Week.push, Self.evening.id, Self.evening.id),
            (Week.push, Self.evening.id, UUID()),
            (Week.push, UUID(), shared.id),
        ] {
            var changed = routine
            changed.move(workout, from: source, to: target, finishes: [], now: Week.nov(24))
            #expect(changed == routine)
        }
    }
}
