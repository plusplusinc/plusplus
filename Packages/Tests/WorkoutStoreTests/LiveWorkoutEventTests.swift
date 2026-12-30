import Foundation
import Testing
@testable import WorkoutStore

/// The events with a rule of their own in `LiveWorkout.handling(_:at:)`: time passing, and an
/// edit. A tap is `applying(_:at:)`'s, held by its own tests and the walk.
@Suite("Workout event")
struct LiveWorkoutEventTests {
    static let start = LiveWorkoutSituationTests.start

    static func started(_ workout: Workout) -> LiveWorkout {
        LiveWorkoutSituationTests.started(workout)
    }

    @Test("""
    Time passing logs a count run out and begins the count out of a rest over, and nothing with \
    no rest before the set
    """)
    func timePassing() throws {
        var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 2 }
        plank.plan.target = .time(seconds: 20)
        plank.setRest(20)
        var live = try #require(Self.started(Workout(exercises: [plank]))
            .handling(.startLanded, at: Self.start))
        let first = try #require(live.timedSet)
        // Run out 40 s ago, and its rest over since: the set at its full time, ended at its end,
        // and the next set's "Start in" from now.
        let late = live.workoutSession.date(ofClock: first.endClock + 40)
        live = try #require(live.handling(.timePassed, at: late))
        let logged = try #require(live.workoutSession.sets.last)
        #expect(live.workoutSession.sets.count == 1)
        #expect(logged.numbers.target == .time(seconds: 20))
        #expect(logged.clockWhenLogged == first.endClock)
        let next = try #require(live.setCount)
        #expect(next.set == live.currentSet)
        #expect(live.situation(at: late) == .countingIn(next))

        // With no rest before it, the next exercise waits for the screen to come to rest on it.
        var push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 1 }
        push.setRest(0)
        var bench = try WorkoutExercise.builtIn("Dumbbell bench press") { $0.sets = 1 }
        bench.setRest(0)
        var reps = try #require(Self.started(Workout(exercises: [push, bench]))
            .handling(.startLanded, at: Self.start))
        let up = reps.workoutSession.date(ofClock: 1)
        let firstPush = try #require(reps.currentSet)
        reps = try #require(reps.handling(.did(.log(firstPush)), at: up))
        let set = try #require(reps.currentSet)
        let later = up.addingTimeInterval(40)
        #expect(reps.situation(at: later) == .comingUp(set))
        #expect(reps.handling(.timePassed, at: later) == reps)
        let arrived = try #require(reps.handling(.arrived, at: later))
        #expect(try arrived.situation(at: later) == .countingIn(#require(arrived.setCount)))
    }

    @Test(
        "An edit drops a count whose set's measure flipped, and keeps one whose time only changed",
    )
    func editedCount() throws {
        var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 2 }
        plank.plan.target = .time(seconds: 20)
        let live = try #require(Self.started(Workout(exercises: [plank]))
            .handling(.startLanded, at: Self.start))
        let count = try #require(live.workoutSession.count)

        var longer = live.workout
        longer.exercises[0].plan.target = .time(seconds: 40)
        let kept = try #require(live.handling(.edited(longer), at: Self.start))
        #expect(kept.workout == longer)
        #expect(kept.workoutSession.count == count)
        #expect(kept.timedSet?.length == 40)

        // Flipped mid-count: the count goes with its measure, and the set opens on a fresh
        // "Start in" from the edit, as a set up does after any edit.
        var asReps = live.workout
        asReps.exercises[0].plan.target = .reps(10)
        let midCount = live.workoutSession.date(ofClock: 2)
        let dropped = try #require(live.handling(.edited(asReps), at: midCount))
        #expect(dropped.workout == asReps)
        let fresh = try #require(dropped.setCount)
        #expect(fresh != count)
        #expect(dropped.situation(at: midCount) == .countingIn(fresh))
    }

    @Test("""
    An edit up on a set begins the count due for the set it leaves current; coming up or \
    resting, it begins none; one that changes neither stores nothing new
    """)
    func editBeginsCountDue() throws {
        var push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 2 }
        push.setRest(20)
        var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 2 }
        plank.plan.target = .time(seconds: 20)
        let fresh = Self.started(Workout(exercises: [push, plank]))
        let landed = try #require(fresh.handling(.startLanded, at: Self.start))
        // Up on the first push-up, its "Start in" over.
        let up = landed.workoutSession.date(ofClock: 3)
        guard case .doing = landed.situation(at: up) else {
            Issue.record("not up on the push-up: \(landed.situation(at: up))")
            return
        }

        // Its row deleted: the plank is current, its "Start in" from the edit.
        var deleted = landed.workout
        deleted.exercises.removeFirst()
        let onPlank = try #require(landed.handling(.edited(deleted), at: up))
        let plankCount = try #require(onPlank.setCount)
        #expect(plankCount.set.row == plank.id)
        #expect(onPlank.situation(at: up) == .countingIn(plankCount))

        // Its row changed to a time: a "Start in" from the edit for the same set.
        var timed = landed.workout
        timed.exercises[0].plan.target = .time(seconds: 30)
        let flipped = try #require(landed.handling(.edited(timed), at: up))
        let flippedCount = try #require(flipped.setCount)
        #expect(flippedCount.set == landed.currentSet)
        #expect(flippedCount != landed.workoutSession.count)
        #expect(flipped.situation(at: up) == .countingIn(flippedCount))

        // A name, or another row's sets: nothing new stored.
        var named = landed.workout
        named.name = "Renamed"
        named.exercises[1].plan.sets = 3
        #expect(landed.handling(.edited(named), at: up)?.workoutSession == landed.workoutSession)

        // Coming up, before Start's landing: the landing begins it.
        var freshTimed = fresh.workout
        freshTimed.exercises[0].plan.target = .time(seconds: 30)
        #expect(fresh.handling(.edited(freshTimed), at: Self.start)?.workoutSession.count == nil)

        // Resting before the next push-up: the rest's end begins it.
        let first = try #require(landed.currentSet)
        let resting = try #require(landed.handling(.did(.log(first)), at: up))
        guard case .resting = resting.situation(at: up) else {
            Issue.record("not resting: \(resting.situation(at: up))")
            return
        }
        var restingTimed = resting.workout
        restingTimed.exercises[0].plan.target = .time(seconds: 30)
        #expect(resting.handling(.edited(restingTimed), at: up)?.workoutSession.count == nil)
    }

    @Test("""
    A set added after the last one logged opens on its "Start in" from the edit, or begins none \
    while the last set's rest runs
    """)
    func addedAfterAllLogged() throws {
        for rest in [0, 20] {
            var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 1 }
            plank.plan.target = .time(seconds: 20)
            plank.setRest(rest)
            let landed = try #require(Self.started(Workout(exercises: [plank]))
                .handling(.startLanded, at: Self.start))
            let only = try #require(landed.currentSet)
            let done = landed.workoutSession.date(ofClock: 5)
            let logged = try #require(landed.handling(.did(.log(only)), at: done))
            #expect(logged.situation(at: done) == .allLogged)
            var more = logged.workout
            more.exercises[0].plan.sets = 2
            let added = try #require(logged.handling(.edited(more), at: done))
            if rest == 0 {
                let count = try #require(added.setCount)
                #expect(added.situation(at: done) == .countingIn(count))
            } else {
                #expect(added.workoutSession.count == nil)
                guard case .resting = added.situation(at: done) else {
                    Issue.record("not resting: \(added.situation(at: done))")
                    continue
                }
            }
        }
    }

    @Test("""
    Per side switched on and off mid-count: each edit leaves a count for the set now current \
    and none for a set gone, and logs nothing
    """)
    func perSideMidCount() throws {
        var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 2 }
        plank.plan.target = .time(seconds: 20)
        let live = try #require(Self.started(Workout(exercises: [plank]))
            .handling(.startLanded, at: Self.start))
        let midCount = live.workoutSession.date(ofClock: 4)
        #expect(live.timedSet?.set.side == nil)

        var settings = plank.exercise.settings
        settings.isPerSide = true
        let sided = Exercise(
            builtIn: plank.exercise,
            customized: Customization(of: plank.exercise, to: settings),
        )
        var perSide = live.workout
        perSide.exercises[0] = WorkoutExercise(id: plank.id, exercise: sided, plan: plank.plan)
        let on = try #require(live.handling(.edited(perSide), at: midCount))
        let onCount = try #require(on.workoutSession.count)
        #expect(onCount.set == on.currentSet)
        #expect(onCount.set.side != nil)
        #expect(on.workoutSession.sets.isEmpty)

        let off = try #require(on.handling(.edited(live.workout), at: midCount))
        let offCount = try #require(off.workoutSession.count)
        #expect(offCount.set == off.currentSet)
        #expect(offCount.set.side == nil)
        #expect(off.workoutSession.sets.isEmpty)
    }
}

extension LiveWorkoutEventTests {
    @Test("""
    An edit on the screen's way to a set, as out of a rest, leaves the count it makes due to \
    the landing, a full "Start in" from there
    """)
    func editOnTheWayLeavesCountToLanding() throws {
        var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 1 }
        plank.plan.target = .time(seconds: 20)
        plank.setRest(10)
        var side = try WorkoutExercise.builtIn("Plank") { $0.sets = 1 }
        side.plan.target = .time(seconds: 20)
        let landed = try #require(Self.started(Workout(exercises: [plank, side]))
            .handling(.startLanded, at: Self.start))
        let first = try #require(landed.timedSet)
        // The plank runs out, its rest ends, and the rest's end begins the next count.
        let ranOut = try #require(landed.handling(
            .timePassed,
            at: landed.workoutSession.date(ofClock: first.endClock),
        ))
        let rest = try #require(ranOut.rest())
        let leave = ranOut.workoutSession.date(ofClock: rest.leaveClock)
        let moving = try #require(ranOut.handling(.arrived, at: leave))
        #expect(moving.setCount != nil)

        // Per side switched on as the list moves, half a second out of the rest.
        var settings = side.exercise.settings
        settings.isPerSide = true
        var perSide = moving.workout
        perSide.exercises[1] = WorkoutExercise(
            id: side.id,
            exercise: Exercise(
                builtIn: side.exercise,
                customized: Customization(of: side.exercise, to: settings),
            ),
            plan: side.plan,
        )
        let edit = leave.addingTimeInterval(0.5)
        let onTheWay = try #require(moving.handling(
            .edited(perSide, isOnTheWay: true),
            at: edit,
        ))
        #expect(onTheWay.setCount == nil)
        let landing = leave.addingTimeInterval(1.5)
        let arrived = try #require(onTheWay.handling(.arrived, at: landing))
        let fromLanding = try #require(arrived.setCount)
        #expect(fromLanding.set.side != nil)
        let startIn = Double(arrived.startIn(before: fromLanding.set))
        #expect(startIn > 0)
        #expect(fromLanding.startClock >= arrived.workoutSession.clock(at: landing) + startIn)

        // At rest, the edit begins it itself, and the landing it never has keeps nothing back.
        let atRest = try #require(moving.handling(.edited(perSide), at: edit))
        let fromEdit = try #require(atRest.setCount)
        #expect(fromEdit.set == fromLanding.set)
        #expect(fromEdit.startClock < fromLanding.startClock)
    }

    @Test("""
    A device catching up changes nothing in "Start in", mid-count, in a rest still running, or \
    paused however long; past a rest's end it begins the next set's count, once
    """)
    func catchingUpChangesOnlyWhatIsDue() throws {
        var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 2 }
        plank.plan.target = .time(seconds: 20)
        plank.setRest(20)
        let landed = try #require(Self.started(Workout(exercises: [plank]))
            .handling(.startLanded, at: Self.start))
        let first = try #require(landed.currentSet)

        let inStartIn = Self.start.addingTimeInterval(2)
        guard case .countingIn = landed.situation(at: inStartIn) else {
            Issue.record("not in Start in: \(landed.situation(at: inStartIn))")
            return
        }
        #expect(landed.catchingUp(at: inStartIn) == landed)

        let midCount = landed.workoutSession.date(ofClock: 10)
        #expect(landed.catchingUp(at: midCount) == landed)

        // Paused mid-count and left long past the count's end: nothing is logged.
        let paused = try #require(landed.handling(.did(.pause), at: midCount))
        #expect(paused.catchingUp(at: midCount.addingTimeInterval(300)) == paused)

        // Logged early, its rest still running.
        let resting = try #require(landed.handling(.did(.log(first)), at: midCount))
        let inRest = midCount.addingTimeInterval(5)
        guard case .resting = resting.situation(at: inRest) else {
            Issue.record("not resting: \(resting.situation(at: inRest))")
            return
        }
        #expect(resting.catchingUp(at: inRest) == resting)

        // Back long after the rest ended: the next set's "Start in" from then, and a second
        // catch-up at the same moment adds nothing.
        let late = midCount.addingTimeInterval(60)
        let caught = try #require(resting.catchingUp(at: late))
        let next = try #require(caught.setCount)
        #expect(next.set == caught.currentSet)
        #expect(caught.situation(at: late) == .countingIn(next))
        #expect(caught.workoutSession.sets.count == 1)
        #expect(caught.catchingUp(at: late) == caught)
    }
}
