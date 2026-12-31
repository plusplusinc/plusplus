import Foundation
import Testing
import WorkoutStore

/// Which subroutine a finish counts for, a run in both of `RoutineTests`' subroutines: in the
/// evenings after Push, Pull, and Legs.
extension RoutineTests {
    private static let long = {
        var long = evening
        long.add(run)
        return long
    }()

    private static let shared = Routine([long, morning])

    private func counting(
        _ workout: UUID = run,
        in routine: Routine = shared,
        from started: UUID? = nil,
        after finishes: [WorkoutFinish] = [],
        on day: Int = 24,
    ) -> UUID? {
        routine.subroutine(
            counting: workout,
            startedFrom: started,
            finishes: finishes,
            now: Week.nov(day),
            calendar: Week.calendar,
        )
    }

    /// Each subroutine's outlook on Nov 24, in their order.
    private func outlooks(
        of routine: Routine,
        after finishes: [WorkoutFinish],
    ) -> [Subroutine.Outlook] {
        routine.subroutines.map {
            $0.outlook(finishes: finishes, now: Week.nov(24), calendar: Week.calendar)
        }
    }

    @Test("A workout counts for the subroutine it was started from, where that has the workout")
    func startedFrom() {
        #expect(counting(from: Self.long.id) == Self.long.id)
        #expect(counting(Week.push, from: Self.morning.id) == Self.long.id)
        #expect(counting(from: UUID()) == Self.morning.id)
    }

    @Test("Started from none, it counts for the one with it up today, the earlier of two")
    func upToday() {
        #expect(counting() == Self.morning.id)
        // The evenings' turn has come around to the run, and the mornings' is done.
        let finishes = [
            Week.done(Week.legs, 23),
            Week.done(Self.run, 24, 8, for: Self.morning.id),
        ]
        #expect(counting(after: finishes) == Self.long.id)
    }

    @Test("With it up in none today, it counts for the one whose turn for it is soonest")
    func soonestTurn() {
        // Saturday: the mornings' next is Monday, the evenings' run after Push, Pull, and Legs.
        #expect(counting(on: 28) == Self.morning.id)
        // After Pull, Legs is Tuesday's and the evenings' run Thursday's, before Sunday's.
        let weekly = Self.subroutine([Self.run], at: 7, on: [1])
        let routine = Routine([weekly, Self.long])
        let finishes = [Week.done(Week.pull, 23)]
        #expect(counting(in: routine, after: finishes) == Self.long.id)
    }

    @Test("A workout's day is its turn's, whichever subroutine it is in, once finishes are read")
    func turnsDay() {
        func outlook(_ routine: Routine, isRead: Bool = true) -> Routine.Outlook {
            Routine.Outlook(routine.subroutines.map { subroutine in
                .init(subroutine, isRead ? subroutine.outlook(
                    finishes: [Week.done(Week.push, 23)],
                    now: Week.nov(24),
                    calendar: Week.calendar,
                ) : Subroutine.Outlook(rows: subroutine.order))
            }, calendar: Week.calendar)
        }
        func day(_ workout: UUID, from started: UUID? = nil) -> Date? {
            outlook(Self.shared).turn(of: workout, startedFrom: started)?.outlook.days[workout]
        }
        let days = [24, 27].map { Week.calendar.startOfDay(for: Week.nov($0)) }
        #expect(day(Week.pull) == days[0])
        #expect(day(Self.run) == days[0])
        // The evenings' run is after Tuesday's Pull and Thursday's Legs.
        #expect(day(Self.run, from: Self.long.id) == days[1])
        #expect(day(UUID()) == nil)

        #expect(outlook(Self.shared).saysWhen)
        #expect(outlook(Self.shared, isRead: false).isSet)
        #expect(!outlook(Self.shared, isRead: false).saysWhen)
        // One with no days says nothing alone, and doesn't quiet another.
        let noDays = Subroutine(order: [Week.push])
        #expect(!outlook(Routine([noDays])).saysWhen)
        #expect(outlook(Routine([noDays, Self.morning])).saysWhen)
    }

    @Test("With no days on any that has it, it counts for the first; with none having it, none")
    func noDays() {
        let first = Subroutine(order: [Week.push, Self.run])
        let second = Subroutine(order: [Self.run])
        #expect(counting(in: Routine([first, second])) == first.id)
        #expect(counting(in: Routine([second, first])) == second.id)
        #expect(counting(UUID()) == nil)
    }

    @Test("A finish stored for no subroutine counts for each with its workout")
    func countsForEach() {
        // The mornings' second run is next, and the evenings' first after the run.
        let easy = UUID()
        var morning = Self.morning
        morning.add(easy)
        let outlook = outlooks(
            of: Routine([Self.long, morning]),
            after: [Week.done(Self.run, 24, 8)],
        )
        #expect(outlook.map { $0.upNext?.workoutID } == [Week.push, easy])
        #expect(outlook.map { $0.doneToday } == [[Self.run], [Self.run]])
    }

    @Test("A finish stored for one, there still or removed, moves no other and isn't done in it")
    func countsForOne() {
        let finishes = [Week.done(Week.push, 23, for: Self.long.id)]
        for id in [Self.morning.id, UUID()] {
            let stored = finishes + [Week.done(Self.run, 24, 8, for: id)]
            let outlook = outlooks(of: Self.shared, after: stored)
            #expect(outlook[0].upNext == Week.upNext(Self.long, finishes, on: 24))
            #expect(outlook[0].doneToday.isEmpty)
            #expect(outlook[1].doneToday == (id == Self.morning.id ? [Self.run] : []))
            #expect(outlook[1].upNext?.isUp == (id != Self.morning.id))
        }
    }
}
