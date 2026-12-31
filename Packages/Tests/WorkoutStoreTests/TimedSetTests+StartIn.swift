import Foundation
import Testing
@testable import WorkoutRules

extension TimedSetTests {
    @Test("A reps set's Start in counts through its hold; logged, the next set begins none")
    func reps() throws {
        let workout = try Workout(exercises: [WorkoutExercise.builtIn("Push-up") { $0.sets = 2 }])
        let live = Self.begun(workout)
        let lead = Self.lead
        #expect(live.workoutSession.count?.startClock == lead)
        #expect(live.countStage(at: Self.at(lead - LiveWorkout.startInHold)) == .startIn)
        #expect(live.countStage(at: Self.at(lead)) == nil, "Over, the set stands")
        let after = try Self.logged(live, at: lead + 1)
        let first = after.workoutSession.sets.first
        #expect(first?.numbers == first?.plannedNumbers)
        #expect(after.workoutSession.count == nil)
        #expect(Self.landed(after, at: lead + 2).workoutSession.count == nil)
    }

    @Test("Start in comes as each exercise does, 5 s before a set's other side, none between sets")
    func startInBefore() throws {
        let squat = try WorkoutExercise.builtIn("Bulgarian split squat") { $0.sets = 2 }
        let bench = try WorkoutExercise.builtIn("Dumbbell bench press") { $0.sets = 2 }
        let goblet = try WorkoutExercise.builtIn("Goblet squat") { $0.sets = 2 }
        var workout = Workout(exercises: [squat, bench, goblet])
        workout.join(workout.exercises[1].id, .below)
        let order = workout.setOrder
        let leads = order.indices.map { index in
            Workout.startIn(before: order[index], after: index > 0 ? order[index - 1] : nil)
        }
        let first = LiveWorkout.startIn
        let side = LiveWorkout.startInSides
        // Left, right, left, right; then the superset's members alternating, two rounds.
        #expect(leads == [first, side, 0, side, first, first, first, first], "\(leads)")
    }

    @Test("The workout's time starts as the first Start in's hold ends, or at a log before")
    func timeStartsWithFirstSet() throws {
        let push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 2 }
        let workout = Workout(exercises: [push])
        let made = WorkoutSession(workoutID: workout.id, workoutName: "Test", startedAt: Self.at(0))
        let lead = Self.lead
        let landed = LiveWorkout(workout: workout, workoutSession: made)
            .landingStart(at: Self.at(0.5))
        // "Start in" counts up to zero, where the set and the time begin.
        #expect(landed.clock(at: Self.at(0.5)) == -lead)
        #expect(landed.count?.startClock == 0)
        #expect(landed.elapsed(at: Self.at(3)) == .zero)
        #expect(landed.elapsed(at: Self.at(0.5 + lead + 1)) == .seconds(1))

        // Logged 2 s into "Start in": the time starts at the log, and the rest with it.
        let live = LiveWorkout(workout: workout, workoutSession: landed)
        let logged = try Self.logged(live, at: 2.5)
        #expect(logged.workoutSession.startedAt == Self.at(2.5))
        #expect(logged.workoutSession.sets.first?.clockWhenLogged == 0)

        // Skip rest a moment after a log: the rest keeps its length, and holds what it had left.
        let skipped = LiveWorkout(
            workout: workout,
            workoutSession: logged.workoutSession.logging(
                PlannedSet(row: push.id, round: 9, side: nil),
                of: push,
                at: Self.at(13.1),
            ),
        )
        let over = LiveWorkout(
            workout: workout,
            workoutSession: skipped.skippingRest(at: Self.at(13.3)),
        )
        let tap = over.workoutSession.clock(at: Self.at(13.3))
        let rest = try #require(over.rest())
        #expect(rest.length == skipped.rest()?.length)
        #expect(rest.skippedAt == tap)
        #expect(rest.shownLeft(atClock: tap + 5) == rest.remaining(atClock: tap))

        // A device clock set back under way never reads as a time not started.
        #expect(logged.workoutSession.clock(at: Self.at(-100)) == 0)

        // Under way, a landing only begins a count: the clock is never set back.
        #expect(logged.landingStart(at: Self.at(30)).startedAt == Self.at(2.5))
        let resumed = WorkoutSession(
            workoutID: workout.id,
            workoutName: "Test",
            startedAt: Self.at(0),
            pausedSeconds: 3,
        )
        var paused = made
        paused.pausedAt = Self.at(0.2)
        for kept in [resumed, paused] {
            let live = LiveWorkout(workout: workout, workoutSession: kept)
            #expect(live.landingStart(at: Self.at(10)).startedAt == Self.at(0))
        }
        // A landing that waited, as on the phone being unlocked, loses none of the time.
        let late = LiveWorkout(workout: workout, workoutSession: made)
            .landingStart(at: Self.at(180))
        #expect(late.startedAt == Self.at(0))
        #expect(late.count?.startClock == 180 + lead)
    }

    @Test("Reopened in Start in or its 0:00 hold, the screen opens on it where the clock says")
    func reopenedInStartIn() throws {
        let plank = try Self.begun(Self.workout())
        let push = try Self.begun(Workout(exercises: [
            WorkoutExercise.builtIn("Push-up") { $0.sets = 1 },
        ]))
        let hold = Self.lead - LiveWorkout.startInHold / 2
        for live in [plank, push] {
            for second in [2, hold] {
                #expect(LiveWorkoutPhase(resuming: live, at: Self.at(second)) == .countingIn)
                // Its count is kept, not begun again from the relaunch.
                #expect(live.beginningCount(at: Self.at(second)) == live.workoutSession)
            }
            #expect(LiveWorkoutPhase(resuming: live, at: Self.at(Self.lead)) == .running)
        }
        #expect(plank.timedSet?.startIn(atClock: 2) == Self.lead - 2)
    }

    @Test("After a rest onto another exercise, Start in runs from where the rest moved on")
    func startInAfterRest() throws {
        var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 1 }
        plank.plan.target = .time(seconds: 30)
        plank.setRest(20)
        let push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 1 }
        let live = Self.started(Workout(exercises: [plank, push]))
        // Counts 10 to 40, then rests 40 to 60, holding 0:00 a moment.
        let after = try Self.logged(live, at: 40)
        #expect(after.beginningCount(at: Self.at(50)).count == nil, "Not while the rest runs")
        #expect(after.beginningCount(at: Self.at(60.5)).count == nil, "Nor while it holds 0:00")
        let leave = 60 + LiveWorkout.restHold
        let begun = Self.landed(after, at: leave + 0.5)
        #expect(begun.workoutSession.count?.startClock == leave + Self.lead)
        #expect(begun.countStage(at: Self.at(leave + 1)) == .startIn)
    }

    /// The plan puts the plank's second set right after its first, but the row was done
    /// between them: the plank comes up again, as another exercise's set did last.
    @Test("Back on an exercise after another's set, Start in runs, on the phone, Watch, and card")
    func startInComingBack() throws {
        var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 2 }
        plank.plan.target = .time(seconds: 30)
        plank.setRest(0)
        var row = try WorkoutExercise.builtIn("Barbell row") { $0.sets = 1 }
        row.setRest(60)
        // Plank 1 counts 10 to 40; then the plank goes below the row, which is up.
        var after = try Self.logged(Self.started(Workout(exercises: [plank, row])), at: 40)
        after.workout.move(plank.id, to: .end)
        let back = try Self.logged(Self.landed(after, at: 41), at: 50)
        let rest = try #require(back.rest())
        #expect(rest.next.row == plank.id)
        let leave = rest.leaveClock
        let lead = Self.lead

        let begun = Self.landed(back, at: leave + 0.5)
        #expect(begun.workoutSession.count?.startClock == leave + lead, "From the rest's end")
        let skipped = back.skippingRest(at: Self.at(80))
        let skip = 80 + LiveWorkout.skipHold
        #expect(skipped.count?.startClock == skip + lead, "From the skip")
        let card = try #require(back.activityState(
            at: Self.at(80),
            locale: Locale(identifier: "en_US"),
        ))
        #expect(card.nextCount?.start == back.workoutSession.date(ofClock: leave + lead))
        let face = try #require(back.watchFace(at: Self.at(leave + 0.5)))
        #expect(face.countLeft == Double(LiveWorkout.startIn))
    }

    /// Unsettled after either edit, "Start in" would sit at 0:00 with no key, or hold over a
    /// count already running.
    @Test("""
    An edit settles on its set's count under a rest made longer, which stays over, and on \
    another set's, up
    """)
    func settleEditOfAnotherSet() throws {
        let logged = try Self.logged(Self.started(Self.workout()), at: 22)
        let arrived = try #require(logged.handling(.arrived, at: Self.at(23)))
        let count = try #require(arrived.setCount)
        var longer = arrived.workout
        longer.exercises[0].setRest(60)
        let live = try #require(arrived.handling(.edited(longer), at: Self.at(24)))
        // The rest was over: the longer one never runs again (`LiveWorkout.keepingRestOver`).
        #expect(live.situation(at: Self.at(24)) == .countingIn(count))
        var running = LiveWorkoutPhase.running
        running.settleEdit(on: live, upOn: count.set, from: nil, at: Self.at(24))
        #expect(running == .countingIn, "Its Start in still runs")
        var countingIn = LiveWorkoutPhase.countingIn
        let up = Self.at(count.startClock + 1)
        let other = SetCount(set: count.set, startClock: 99)
        countingIn.settleEdit(on: live, upOn: count.set, from: other, at: up)
        #expect(countingIn == .running, "The edit put a count already running in its place")
    }

    @Test("Reps turned to a time during the first Start in: the time still starts as it ends")
    func editInFirstStartIn() throws {
        let push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 2 }
        let workout = Workout(exercises: [push])
        let made = LiveWorkout(workout: workout, workoutSession: WorkoutSession(
            workoutID: workout.id,
            workoutName: "Test",
            startedAt: Self.at(0),
        ))
        let landed = try #require(made.handling(.startLanded, at: Self.at(0)))
        var timed = workout
        timed.exercises[0].plan.target = .time(seconds: 30)
        let edited = try #require(landed.handling(.edited(timed), at: Self.at(3)))
        #expect(edited.workoutSession.count?.startClock == 0)
        let elapsed = edited.workoutSession.elapsed(at: Self.at(3 + Self.lead))
        #expect(elapsed <= .seconds(1), "The time ran through Start in: \(elapsed)")
    }

    /// `timeStartsWithFirstSet`'s paused case lands at 10 s, where another check refuses it.
    @Test("A landing under a second in, after a pause, leaves the start where it was")
    func landingAfterPause() throws {
        let workout = try Workout(exercises: [.builtIn("Push-up")])
        let resumed = WorkoutSession(
            workoutID: workout.id,
            workoutName: "Test",
            startedAt: Self.at(0),
        )
        .pausing(at: Self.at(0.3))
        .resuming(at: Self.at(10))
        let landed = LiveWorkout(workout: workout, workoutSession: resumed)
            .landingStart(at: Self.at(10.2))
        #expect(landed.startedAt == Self.at(0))
        #expect(landed.pauses.allSatisfy { $0.start >= landed.startedAt })
    }
}
