import Foundation
import Testing
@testable import WorkoutStore

/// Turning Per side on or off mid-workout: the sets already done stay done, and the workout goes
/// on from the first set not done.
@Suite("Per side switched mid-workout")
struct PerSideSwitchTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1000)

    /// The built-in split squat, per side as it ships, or with Per side turned off.
    private static func splitSquat(perSide: Bool) throws -> Exercise {
        let shipped = try Exercise.builtIn(named: "Bulgarian split squat")
        guard !perSide else { return shipped }
        var settings = shipped.settings
        settings.isPerSide = false
        return Exercise(builtIn: shipped, customized: Customization(of: shipped, to: settings))
    }

    /// A workout of one split squat row of three sets, Per side as `perSide`.
    private static func live(perSide: Bool, after rows: [WorkoutExercise] = []) throws
        -> LiveWorkout
    {
        let exercise = try splitSquat(perSide: perSide)
        var plan = exercise.defaultPlan(in: .pounds)
        plan.sets = 3
        let workout = Workout(exercises: [WorkoutExercise(exercise: exercise, plan: plan)] + rows)
        return LiveWorkout(
            workout: workout,
            workoutSession: WorkoutSession(
                workoutID: workout.id,
                workoutName: "Legs",
                startedAt: start,
            ),
        )
    }

    /// `live` with `sets` of its first row logged: each a round and its side.
    private static func logging(_ sets: [(Int, Side?)], on live: LiveWorkout) -> LiveWorkout {
        var logged = live
        let row = live.workout.exercises[0]
        for (round, side) in sets {
            logged.workoutSession = logged.workoutSession.logging(
                PlannedSet(row: row.id, round: round, side: side),
                of: row,
                at: start,
            )
        }
        return logged
    }

    /// `live` with its first row's Per side switched to `perSide`, as Customize does.
    private static func switching(_ live: LiveWorkout, perSide: Bool) throws -> LiveWorkout {
        var switched = live
        let row = live.workout.exercises[0]
        switched.workout.exercises[0] = try WorkoutExercise(
            id: row.id,
            exercise: splitSquat(perSide: perSide),
            plan: row.plan,
            supersetID: row.supersetID,
            roundRest: row.roundRest,
        )
        return switched
    }

    @Test("Turned on after 2 of 3 sets: on at set 3, left, two sets' bars full")
    func turnedOn() throws {
        let done = try Self.logging([(1, nil), (2, nil)], on: Self.live(perSide: false))
        let live = try Self.switching(done, perSide: true)
        let row = live.workout.exercises[0].id
        #expect(live.currentSet == PlannedSet(row: row, round: 3, side: .left))
        #expect(live.workout.progress(of: row, logged: live.workoutSession.sets)
            == RowProgress(done: 2, total: 3, sidesDone: 0))
        #expect(live.line(of: row).map(\.state) == [.logged, .logged, .current])
        #expect(live.bars(of: row, upTo: live.currentSet)
            == [[.done, .done], [.done, .done], [.current, .toDo]])
        #expect(live.logText == "Log left")
        #expect(live.line(of: row).map(\.set?.side) == [nil, nil, .left])
        #expect(live.line(of: row).allSatisfy { $0.set != nil }, "Done whole, a set opens whole")
    }

    @Test("Turned off after both sides of 2 of 3 sets: on at set 3")
    func turnedOff() throws {
        let done = try Self.logging(
            [(1, .left), (1, .right), (2, .left), (2, .right)],
            on: Self.live(perSide: true),
        )
        let live = try Self.switching(done, perSide: false)
        let row = live.workout.exercises[0].id
        #expect(live.currentSet == PlannedSet(row: row, round: 3, side: nil))
        #expect(live.workout.progress(of: row, logged: live.workoutSession.sets)
            == RowProgress(done: 2, total: 3))
        #expect(live.line(of: row).map(\.state) == [.logged, .logged, .current])
        #expect(live.bars(of: row, upTo: live.currentSet) == [[.done], [.done], [.current]])
        #expect(live.logText == "Log last set")
    }

    @Test("Turned off with one side of a set done: that set is still to do, and Log lists it once")
    func turnedOffHalfway() throws {
        var done = try Self.logging([(1, .left), (1, .right)], on: Self.live(perSide: true))
        let item = done.workout.exercises[0]
        let plan = item.plannedNumbers(round: 2)
        done.workoutSession = done.workoutSession.logging(
            PlannedSet(row: item.id, round: 2, side: .left),
            of: item,
            done: SetNumbers(target: .reps(6), weight: plan.weight),
            at: Self.start,
        )
        var live = try Self.switching(done, perSide: false)
        let row = live.workout.exercises[0].id
        #expect(live.currentSet == PlannedSet(row: row, round: 2, side: nil))
        live = Self.logging([(2, nil), (3, nil)], on: live)
        #expect(live.isDone)
        let rounds = live.workoutSession.loggedExercises(in: .builtIn).flatMap(\.rounds)
        #expect(rounds.map(\.round) == [1, 2, 3])
        #expect(rounds[1].counted.numbers == plan, "Set 2 reads as done whole, not its left")
        #expect(rounds[1].ways.isEmpty)
        #expect(live.workoutSession.setsDone == 3)
    }

    @Test("Turned on in a superset: the member goes on in its next round, left")
    func turnedOnInSuperset() throws {
        let push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 3 }
        var live = try Self.live(perSide: false, after: [push])
        live.workout.join(live.workout.exercises[0].id, .below)
        let squat = live.workout.exercises[0].id
        for set in live.workout.setOrder.prefix(2) {
            let item = try #require(live.workout.exercises.first { $0.id == set.row })
            live.workoutSession = live.workoutSession.logging(set, of: item, at: Self.start)
        }
        live = try Self.switching(live, perSide: true)
        #expect(live.currentSet == PlannedSet(row: squat, round: 2, side: .left))
    }

    @Test("A late log of a side whose set was done with no side is not logged again")
    func lateSideLog() throws {
        let done = try Self.logging([(1, nil)], on: Self.live(perSide: false))
        let live = try Self.switching(done, perSide: true)
        let row = live.workout.exercises[0]
        let late = live.workoutSession.logging(
            PlannedSet(row: row.id, round: 1, side: .left),
            of: row,
            at: Self.start,
        )
        #expect(late.sets.count == 1)
    }

    @Test("A set done a side at a time, now planned with none, reads its lesser side's numbers")
    func numbersOfSidesDone() throws {
        var done = try Self.live(perSide: true)
        let row = done.workout.exercises[0]
        let plan = row.plannedNumbers(round: 1)
        for (side, reps) in [(Side.left, 8), (.right, 6)] {
            done.workoutSession = done.workoutSession.logging(
                PlannedSet(row: row.id, round: 1, side: side),
                of: row,
                done: SetNumbers(target: .reps(reps), weight: plan.weight),
                at: Self.start,
            )
        }
        let live = try Self.switching(done, perSide: false)
        let set = PlannedSet(row: row.id, round: 1, side: nil)
        #expect(live.numbers(of: set)?.target == .reps(6))
        #expect(live.sheetParts(of: set).isEmpty, "Its two sides' numbers are not one set's")
        #expect(live.setsToStep(in: set).map(\.side) == [.left, .right], "As it was logged")
    }

    @Test("""
    VoiceOver's last-set line follows the one done rule: turned on after 2 of 3 sets, the right \
    side of set 3 says Finish workout; turned off with a side of set 2 done, set 3 does
    """)
    func lastSetCue() throws {
        let on = try Self.switching(
            Self.logging([(1, nil), (2, nil)], on: Self.live(perSide: false)),
            perSide: true,
        )
        let row = on.workout.exercises[0].id
        let left = PlannedSet(row: row, round: 3, side: .left)
        let right = PlannedSet(row: row, round: 3, side: .right)
        let afterLeft = Self.logging([(3, .left)], on: on)
        #expect(afterLeft.cue(for: .logged(left, byTime: false), at: Self.start) == .set(right))
        let afterRight = Self.logging([(3, .right)], on: afterLeft)
        #expect(afterRight.cue(for: .logged(right, byTime: false), at: Self.start) == .finish)

        let off = try Self.switching(
            Self.logging([(1, .left), (1, .right), (2, .left)], on: Self.live(perSide: true)),
            perSide: false,
        )
        let afterThree = Self.logging([(2, nil), (3, nil)], on: off)
        #expect(afterThree.cue(
            for: .logged(
                PlannedSet(row: off.workout.exercises[0].id, round: 3, side: nil),
                byTime: false,
            ),
            at: Self.start,
        ) == .finish)
    }
}
