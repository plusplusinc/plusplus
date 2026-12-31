import Foundation
import Testing
import WorkoutRules

/// Routine's rows with Loop: the order from the workout next, around, and a change on Routine
/// holding the top row next until a workout is finished. Push, Pull, Legs, Arms, trained every
/// day from Monday Nov 23, 2026 (`RoutineFixture`'s calendar).
@Suite("Routine's rows with Loop")
struct SubroutineRowsTests {
    typealias Week = RoutineFixture

    private static let arms = UUID()
    private static let four = [Week.push, Week.pull, Week.legs, arms]
    private static let plan = Subroutine(trainingDays: Set(1 ... 7), order: four, seed: 9)

    private func rows(_ plan: Subroutine, _ finishes: [WorkoutFinish], on day: Int) -> [UUID] {
        plan.rows(finishes: finishes, now: Week.nov(day, 20), calendar: Week.calendar)
    }

    /// When the edits are made: after the finishes on Nov 23, before any on Nov 24.
    private static let editedAt = Week.nov(23, 19)

    /// `plan` as Routine's `edit` leaves it.
    private func edited(_ plan: Subroutine, _ edit: (inout Subroutine) -> Void) -> Subroutine {
        var edited = plan
        edit(&edited)
        return edited
    }

    @Test("The list starts at the one next and runs on around, the one done last at the bottom")
    func rotation() {
        #expect(rows(Self.plan, [], on: 23) == Self.four)
        let finishes = [Week.done(Week.pull, 23)]
        #expect(rows(Self.plan, finishes, on: 24) == [Week.legs, Self.arms, Week.push, Week.pull])
    }

    @Test("Done today, the next is on top for the next day, and the one done is at the bottom")
    func doneToday() {
        let finishes = [Week.done(Week.legs, 23)]
        let shown = rows(Self.plan, finishes, on: 23)
        #expect(shown.first == Self.arms)
        #expect(shown.last == Week.legs)
        #expect(Week.upNext(Self.plan, finishes, on: 23)?.isUp == false)
        #expect(Subroutine.finished(on: Week.nov(23), finishes: finishes, calendar: Week.calendar)
            == [Week.legs])
        #expect(Subroutine.finished(on: Week.nov(24), finishes: finishes, calendar: Week.calendar)
            .isEmpty)
    }

    @Test(
        "A finish counts on the day its local clock read, midnight included, when clocks change",
        arguments: DayEdge.all,
    )
    func finishedOnTheDay(edge: DayEdge) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: edge.zone))
        let day = try Date(edge.day, strategy: .iso8601)
        let finishes = try edge.finishes.map {
            let at = try Date($0.at, strategy: .iso8601)
            return WorkoutFinish(workoutID: $0.workout, startedAt: at, endedAt: at)
        }
        #expect(Subroutine.finished(on: day, finishes: finishes, calendar: calendar) == edge.today)
    }

    @Test("A row dragged to the top is next, the rows as dropped, until a workout is finished")
    func dragToTop() {
        let finishes = [Week.done(Week.pull, 23)]
        // Shown: Legs, Arms, Push, Pull. Push dragged to the top.
        let dropped = [Week.push, Week.legs, Self.arms, Week.pull]
        let plan = edited(Self.plan) {
            $0.reorder(dropped, finishes: finishes, now: Self.editedAt)
        }
        #expect(rows(plan, finishes, on: 24) == dropped)
        #expect(Week.upNext(plan, finishes, on: 24)?.workoutID == Week.push)
        // Push done: the order goes on from it.
        let after = finishes + [Week.done(Week.push, 24)]
        #expect(rows(plan, after, on: 25) == [Week.legs, Self.arms, Week.pull, Week.push])
        // Something else done instead also ends the hold, the order going on from that one.
        let other = finishes + [Week.done(Self.arms, 24)]
        #expect(rows(plan, other, on: 25) == [Week.pull, Week.push, Week.legs, Self.arms])
    }

    @Test("The one done last dragged to the top is next, though Loop's next would follow it")
    func doneLastToTop() {
        let finishes = [Week.done(Week.pull, 23)]
        let dropped = [Week.pull, Week.legs, Self.arms, Week.push]
        let plan = edited(Self.plan) {
            $0.reorder(dropped, finishes: finishes, now: Self.editedAt)
        }
        #expect(rows(plan, finishes, on: 23) == dropped)
    }

    @Test(
        "The one done last dragged to the top is next where the rows dropped are the stored order",
    )
    func doneLastToTopAsStored() {
        // Push, first in the order, done: shown Pull, Legs, Arms, Push. Push dragged to the top
        // leaves the rows as the order is stored.
        let finishes = [Week.done(Week.push, 23)]
        #expect(rows(Self.plan, finishes, on: 24) == [Week.pull, Week.legs, Self.arms, Week.push])
        let plan = edited(Self.plan) {
            $0.reorder(Self.four, finishes: finishes, now: Self.editedAt)
        }
        #expect(rows(plan, finishes, on: 24) == Self.four)
        #expect(Week.upNext(plan, finishes, on: 24)?.workoutID == Week.push)
    }

    @Test("A reorder below the top keeps the top next, the rows as dropped")
    func reorderBelowTop() {
        let finishes = [Week.done(Week.pull, 23)]
        // Shown: Legs, Arms, Push, Pull. Pull dragged above Push.
        let dropped = [Week.legs, Self.arms, Week.pull, Week.push]
        let plan = edited(Self.plan) {
            $0.reorder(dropped, finishes: finishes, now: Self.editedAt)
        }
        #expect(rows(plan, finishes, on: 24) == dropped)
    }

    @Test("A workout added goes at the bottom and one taken out leaves the rest where they were")
    func addAndRemove() {
        let finishes = [Week.done(Week.pull, 23)]
        let added = UUID()
        let plan = edited(Self.plan) { $0.add(added, finishes: finishes, now: Self.editedAt) }
        #expect(rows(plan, finishes, on: 24)
            == [Week.legs, Self.arms, Week.push, Week.pull, added])
        let removed = edited(plan) {
            $0.remove(Week.legs, finishes: finishes, now: Self.editedAt)
        }
        #expect(rows(removed, finishes, on: 24) == [Self.arms, Week.push, Week.pull, added])
    }

    @Test("A change on Routine before Shuffle was ever on leaves its first draw as without it")
    func changeLeavesFirstDraw() {
        for seed in UInt64(0) ..< 30 {
            let plan = Subroutine(trainingDays: Set(1 ... 7), order: Self.four, seed: seed)
            let held = edited(plan) { $0.reorder(Self.four, finishes: [], now: Week.nov(22)) }
            #expect(held.shuffle != nil, "the reorder held nothing")
            let now = Week.nov(23, 7)
            #expect(
                rows(held.choosing(.shuffle, finishes: [], now: now), [], on: 23)
                    == rows(plan.choosing(.shuffle, finishes: [], now: now), [], on: 23),
                "seed \(seed)",
            )
        }
    }

    @Test("Days changed leave the order and what is next alone")
    func daysChanged() {
        let finishes = [Week.done(Week.pull, 23)]
        let plan = edited(Self.plan) { $0.trainingDays = [2, 4] }
        #expect(plan.shuffle == nil)
        #expect(rows(plan, finishes, on: 24) == rows(Self.plan, finishes, on: 24))
    }

    @Test("An add that leaves the top one next lets a finish not read yet move the order on")
    func finishReadAfterAdd() {
        var plan = Week.plan
        plan.add(UUID(), finishes: [], now: Week.nov(23, 19))
        #expect(Week.upNext(plan, [Week.done(Week.push, 23, 18)], on: 24)?.workoutID == Week.pull)
    }

    @Test("A row held on top stays held through a second change, a finish read late or not")
    func holdKeptThroughSecondChange() {
        let before = [Week.done(Week.push, 22)]
        var plan = Week.plan
        plan.reorder([Week.legs, Week.pull, Week.push], finishes: before, now: Week.nov(23, 9))
        plan.reorder([Week.legs, Week.push, Week.pull], finishes: before, now: Week.nov(23, 10))
        // Done before the drag to the top, and read only after it.
        let late = before + [Week.done(Week.legs, 23, 8)]
        #expect(Week.upNext(plan, late, on: 23)?.workoutID == Week.legs)
    }

    @Test("One done twice today is listed once, by its last finish")
    func doneTwiceToday() {
        let finishes = [
            Week.done(Week.push, 23, 8), Week.done(Week.pull, 23, 9), Week.done(Week.push, 23, 10),
        ]
        #expect(Subroutine.finished(on: Week.nov(23), finishes: finishes, calendar: Week.calendar)
            == [Week.pull, Week.push])
    }
}

/// A day whose edges a calendar check and a comparison against the day's start and end could
/// read differently: each finish at a local time with its offset, and those that count, in order.
struct DayEdge: CustomTestStringConvertible {
    let name: String
    let zone: String
    /// Noon on the day, local.
    let day: String
    let finishes: [(workout: UUID, at: String)]
    let today: [UUID]

    var testDescription: String {
        name
    }

    private static let (push, pull, legs) = (
        RoutineFixture.push,
        RoutineFixture.pull,
        RoutineFixture.legs,
    )

    static let all = [
        Self(
            name: "An ordinary day: it starts at midnight, and the next midnight is the next day",
            zone: "America/New_York",
            day: "2026-11-24T12:00:00-05:00",
            finishes: [
                (push, "2026-11-23T23:59:59-05:00"),
                (pull, "2026-11-24T00:00:00-05:00"),
                (legs, "2026-11-25T00:00:00-05:00"),
            ],
            today: [pull],
        ),
        Self(
            name: "Clocks go forward: 23 hours, either side of the skipped hour",
            zone: "America/New_York",
            day: "2026-03-08T12:00:00-04:00",
            finishes: [
                (push, "2026-03-08T01:59:00-05:00"),
                (pull, "2026-03-08T23:59:00-04:00"),
                (legs, "2026-03-09T00:00:00-04:00"),
            ],
            today: [push, pull],
        ),
        Self(
            name: "Clocks go back: 25 hours, the repeated hour twice and the last one",
            zone: "America/New_York",
            day: "2026-11-01T12:00:00-05:00",
            finishes: [
                (push, "2026-11-01T01:30:00-04:00"),
                (pull, "2026-11-01T01:30:00-05:00"),
                (legs, "2026-11-01T23:30:00-05:00"),
                (push, "2026-11-02T00:00:00-05:00"),
            ],
            today: [push, pull, legs],
        ),
        Self(
            name: "Clocks skip midnight: the day starts at 1 and ends at the next midnight",
            zone: "America/Sao_Paulo",
            day: "2018-11-04T12:00:00-02:00",
            finishes: [
                (push, "2018-11-03T23:59:00-03:00"),
                (pull, "2018-11-04T01:00:00-02:00"),
                (legs, "2018-11-05T00:30:00-02:00"),
            ],
            today: [pull],
        ),
        Self(
            name: "Clocks go back at midnight: the hour before it twice",
            zone: "America/Sao_Paulo",
            day: "2019-02-16T12:00:00-02:00",
            finishes: [
                (push, "2019-02-16T23:30:00-02:00"),
                (pull, "2019-02-16T23:30:00-03:00"),
                (legs, "2019-02-17T00:00:00-03:00"),
            ],
            today: [push, pull],
        ),
    ]
}
