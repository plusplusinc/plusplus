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

    @Test("Into one that shuffles, it goes where an added one would, wherever it was dropped")
    func dealt() {
        // Four with it, and three, which turn a Shuffle chosen back on.
        for runs in [[Self.easy, Self.long, UUID()], [Self.easy, Self.long]] {
            let target = Subroutine(order: runs, ordering: .shuffle, seed: 5)
            var added = target
            added.add(Week.pull, finishes: [], now: Week.nov(24), calendar: Week.calendar)
            #expect(added.inEffect == .shuffle)
            for rows in [[Week.pull] + runs, runs + [Week.pull]] {
                var routine = Routine([Self.evening, target])
                routine.move(
                    Week.pull,
                    from: Self.evening.id,
                    to: target.id,
                    droppedAs: rows,
                    finishes: [],
                    now: Week.nov(24),
                    calendar: Week.calendar,
                )
                #expect(routine[target.id] == added)
            }
        }
    }

    @Test("Out of three that shuffle, the two left take turns, as with one removed")
    func outOfShuffle() {
        let source = Subroutine(
            order: [Week.push, Week.pull, Week.legs],
            ordering: .shuffle,
            seed: 5,
        )
        let finishes = [Week.done(Week.push, 23, for: source.id)]
        var routine = Routine([source, Self.morning])
        routine.move(
            Week.pull,
            from: source.id,
            to: Self.morning.id,
            finishes: finishes,
            now: Week.nov(24),
            calendar: Week.calendar,
        )
        #expect(routine[source.id]?.inEffect == .loop)
        #expect(rows(of: source.id, in: routine, after: finishes) == [Week.legs, Week.push])
    }

    @Test("Done today where it was, it isn't done where it goes, unless no subroutine was named")
    func finishStays() {
        for (named, isDone) in [(Self.evening.id, false), (nil, true)] as [(UUID?, Bool)] {
            let finishes = [Week.done(Week.pull, 24, 8, for: named)]
            let routine = moved(after: finishes)
            let target = routine[Self.morning.id]?
                .outlook(finishes: finishes, now: Week.nov(24), calendar: Week.calendar)
            #expect(target?.doneToday == (isDone ? [Week.pull] : []))
        }
    }

    @Test("What is coming has it on its new days, at its new time, and no longer on the old")
    func upcoming() {
        let evening = Subroutine(
            trainingDays: [3, 5],
            order: [Week.push, Week.pull],
            seed: 1,
            times: WorkoutTimes(.constant, usual: 1080),
        )
        let morning = Subroutine(
            trainingDays: [2, 4, 6],
            order: [Self.easy],
            seed: 2,
            times: WorkoutTimes(.constant, usual: 420),
        )
        func coming(_ routine: Routine) -> [UpcomingWorkout] {
            routine.upcoming(
                finishes: [],
                now: Week.nov(24),
                calendar: Week.calendar,
                minutes: { _ in 30 },
                name: { _ in "" },
            )
            .filter { $0.workoutID == Week.pull }
        }
        var routine = Routine([evening, morning])
        #expect(Set(coming(routine).map(\.subroutineID)) == [evening.id])
        routine.move(
            Week.pull,
            from: evening.id,
            to: morning.id,
            finishes: [],
            now: Week.nov(24),
            calendar: Week.calendar,
        )
        let moved = coming(routine)
        #expect(Set(moved.map(\.subroutineID)) == [morning.id])
        // Tuesday, Nov 24: the run is Wednesday's, so it is Friday's.
        #expect(moved.first?.startsAt == Week.nov(27, 7))
    }

    @Test("The only one moved out leaves its subroutine empty, with nothing up")
    func leavesEmpty() {
        let alone = Subroutine(trainingDays: Set(1 ... 7), order: [Week.pull], seed: 1)
        var routine = Routine([alone, Self.morning])
        routine.move(
            Week.pull,
            from: alone.id,
            to: Self.morning.id,
            finishes: [],
            now: Week.nov(24),
            calendar: Week.calendar,
        )
        #expect(routine[alone.id]?.order.isEmpty == true)
        #expect(routine[alone.id]?.isSet == false)
        #expect(routine[alone.id]?.trainingDays == alone.trainingDays)
    }

    @Test("One that has it refuses it;with Shuffle chosen and three with it, it is dealt a place")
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

extension RoutineMoveTests {
    @Test("Of the places it can go, those named the same are told apart by where their cards are")
    func spokenNames() {
        let named = Subroutine(name: "Morning", seed: 2)
        let added = (3 ... 5).map { Subroutine(seed: $0) }
        func spoken(_ subroutines: [Subroutine], from source: Subroutine) -> [String] {
            let routine = Routine(subroutines)
            let destinations = routine.destinations(for: UUID(), from: source.id)
            return destinations.map { routine.spokenName(of: $0, among: destinations) }
        }
        let main = Self.evening
        #expect(spoken([main, added[0], named, added[1]], from: main)
            == ["New subroutine, number 2", "Morning", "New subroutine, number 4"])
        // The one it is in isn't offered, so its name repeats only among the others.
        #expect(spoken([main, added[0], named, added[1]], from: added[0])
            == ["Main", "Morning", "New subroutine"])
        #expect(spoken([main, added[0], added[1], added[2]], from: added[0])
            == ["Main", "New subroutine, number 3", "New subroutine, number 4"])
    }
}
