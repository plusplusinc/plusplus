import Foundation
import Testing
import WorkoutStore

/// Which comes first of several subroutines, in `RoutineFixture`'s week: evenings, Push, Pull,
/// and Legs at 6:00 PM on Monday, Tuesday, Thursday, Friday, and Saturday; mornings, a run on
/// every weekday at 7:00 AM. Monday is Nov 23, 2026.
@Suite("A routine of several subroutines")
struct RoutineTests {
    typealias Week = RoutineFixture

    static let run = UUID()
    static let evening = subroutine(Week.plan.order, at: 18, on: Week.plan.trainingDays)
    static let morning = subroutine([run], at: 7, on: Set(2 ... 6))
    /// The evenings made first, so the time decides, not the order made.
    static let both = Routine([evening, morning])

    static func subroutine(_ order: [UUID], at hour: Int, on days: Set<Int>) -> Subroutine {
        Subroutine(
            trainingDays: days,
            order: order,
            seed: 1,
            times: WorkoutTimes(.constant, usual: hour * 60),
        )
    }

    private func next(
        _ routine: Routine,
        _ finishes: [WorkoutFinish] = [],
        on day: Int,
    ) -> UpNext? {
        routine.next(finishes: finishes, now: Week.nov(day), calendar: Week.calendar)
    }

    private func upcoming(
        _ routine: Routine,
        _ finishes: [WorkoutFinish] = [],
    ) -> [UpcomingWorkout] {
        routine.upcoming(
            finishes: finishes,
            now: Week.nov(24),
            calendar: Week.calendar,
            minutes: { _ in 0 },
            name: { _ in "" },
        )
    }

    @Test("A routine of one gives its next, the workouts coming, and its outlook as its own")
    func one() {
        let finishes = [Week.done(Week.push, 23)]
        let shuffled = Self.evening.choosing(.shuffle, finishes: finishes, now: Week.nov(24, 7))
        for plan in [Self.evening, shuffled] {
            for day in 24 ... 30 {
                #expect(next(Routine([plan]), finishes, on: day)
                    == Week.upNext(plan, finishes, on: day))
                let outlook = plan.outlook(
                    finishes: finishes,
                    now: Week.nov(day),
                    calendar: Week.calendar,
                )
                #expect(Routine([plan]).outlook(
                    finishes: finishes,
                    now: Week.nov(day),
                    calendar: Week.calendar,
                ) == [outlook])
            }
            #expect(upcoming(Routine([plan]), finishes) == plan.upcoming(
                finishes: finishes,
                now: Week.nov(24),
                calendar: Week.calendar,
                minutes: { _ in 0 },
                name: { _ in "" },
            ))
        }
    }

    @Test("Of two up today, the earlier is next, made second or first")
    func earlier() {
        for routine in [Self.both, Routine([Self.morning, Self.evening])] {
            #expect(next(routine, on: 24)?.workoutID == Self.run)
        }
    }

    @Test("Of two at one time, the one made first is next")
    func sameTime() {
        let run = Self.subroutine([Self.run], at: 18, on: Set(2 ... 6))
        #expect(next(Routine([Self.evening, run]), on: 24)?.workoutID == Week.push)
        #expect(next(Routine([run, Self.evening]), on: 24)?.workoutID == Self.run)
    }

    @Test("A day's own time decides on that day alone")
    func ownTime() {
        var evening = Self.evening
        evening.times = WorkoutTimes(.variable, usual: 1080, byDay: [3: 300])
        let routine = Routine([Self.morning, evening])
        let finishes = [Week.done(Week.push, 23)]
        #expect(next(routine, finishes, on: 24)?.workoutID == Week.pull)
        #expect(next(routine, finishes, on: 26)?.workoutID == Self.run)
    }

    @Test("One done today drops out, whichever goes first, and the other stays up")
    func doneToday() {
        let ran = Week.done(Self.run, 24, 8)
        let lifted = Week.done(Week.push, 24, 8)
        #expect(next(Self.both, [ran], on: 24)?.workoutID == Week.push)
        #expect(next(Self.both, [ran], on: 24)?.isUp == true)
        #expect(next(Self.both, [lifted], on: 24)?.workoutID == Self.run)
        #expect(next(Self.both, [lifted], on: 24)?.isUp == true)
        // Both done: Wednesday's run, before Thursday's Pull.
        let after = next(Self.both, [ran, lifted], on: 24)
        #expect(after?.workoutID == Self.run)
        #expect(after?.upFrom == Week.calendar.startOfDay(for: Week.nov(25)))
    }

    @Test("With none up today, the soonest day is next, though a later one is earlier in its day")
    func soonest() {
        let late = Self.subroutine([Week.push], at: 21, on: [5])
        let early = Self.subroutine([Self.run], at: 7, on: [6])
        #expect(next(Routine([early, late]), on: 25)?.workoutID == Week.push)
    }

    @Test("One missed is today's, at today's time, beside another's of today")
    func missed() {
        // Up since Monday, on Tuesday: a miss is no sooner than the morning's run.
        let finishes = [Week.done(Self.run, 23, 8), Week.done(Week.legs, 21)]
        let up = next(Self.both, finishes, on: 24)
        #expect(up?.workoutID == Self.run)
        #expect(Week.upNext(Self.evening, finishes, on: 24)?.upFrom
            == Week.calendar.startOfDay(for: Week.nov(23)))
    }

    @Test("A run skipped is up the next day, one and not two, and moves no evening")
    func skipped() {
        // Two runs, Monday's done, Tuesday's skipped with Tuesday's Pull done.
        let easy = UUID()
        var morning = Self.morning
        morning.add(easy)
        let finishes = [
            Week.done(Self.run, 23, 8),
            Week.done(Week.push, 23),
            Week.done(Week.pull, 24),
        ]
        let coming = Routine([Self.evening, morning]).upcoming(
            finishes: finishes,
            now: Week.nov(25),
            calendar: Week.calendar,
            minutes: { _ in 0 },
            name: { _ in "" },
        )
        #expect(coming.prefix(3).map(\.startsAt)
            == [Week.nov(25, 7), Week.nov(26, 7), Week.nov(26, 18)])
        #expect(coming.prefix(3).map(\.workoutID) == [easy, Self.run, Week.legs])
    }

    @Test("With no day chosen, or no workout, in any of them, nothing is next or set")
    func nothing() {
        let noDays = Subroutine(order: [Week.push])
        let noWorkouts = Subroutine(trainingDays: [2, 3])
        let routine = Routine([noDays, noWorkouts])
        #expect(!routine.isSet)
        #expect(next(routine, on: 24) == nil)
        #expect(upcoming(routine).isEmpty)
        #expect(Routine([noDays, Self.morning]).isSet)
        #expect(next(Routine([noDays, Self.morning]), on: 24)?.workoutID == Self.run)
    }

    @Test("The workouts coming are each subroutine's own, by when they start")
    func merged() {
        let coming = upcoming(Self.both)
        #expect(coming.prefix(4).map(\.startsAt)
            == [Week.nov(24, 7), Week.nov(24, 18), Week.nov(25, 7), Week.nov(26, 7)])
        #expect(coming.filter { $0.workoutID == Self.run } == upcoming(Routine([Self.morning])))
        #expect(coming.filter { $0.workoutID != Self.run } == upcoming(Routine([Self.evening])))
    }

    @Test("A change to one leaves the others, and a deleted workout leaves each")
    func edits() {
        var routine = Self.both
        routine.edit(Self.morning.id) { $0.trainingDays = [1] }
        #expect(routine[Self.morning.id]?.trainingDays == [1])
        #expect(routine[Self.evening.id] == Self.evening)
        routine.edit(UUID()) { $0.trainingDays = [] }
        #expect(routine[Self.morning.id]?.trainingDays == [1])
        routine.edit(Self.morning.id) { $0.add(Week.pull) }
        let kept = routine.keeping([Self.run, Week.push, Week.legs])
        #expect(kept.subroutines.map(\.order) == [[Week.push, Week.legs], [Self.run]])
    }

    @Test("A routine of none has one, new and empty")
    func neverNone() {
        #expect(Routine([]).subroutines.count == 1)
        #expect(Routine([]).first.order.isEmpty)
    }
}
