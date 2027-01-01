import Foundation
import Testing
@testable import WorkoutRules

/// Going to another exercise mid-workout: which set is next, then and after.
@Suite("Jump to another exercise")
struct JumpTests {
    @Test("With no jump, the sets come in the workout's order")
    func none() throws {
        #expect(try JumpFixture.plain().order == ["0.1", "0.2", "1.1", "1.2", "2.1", "2.2"])
        #expect(try JumpFixture.superset().order == ["0.1", "0.2", "1.1", "2.1", "1.2", "2.2"])
    }

    @Test("A jump forward does that exercise, then goes back to the first set left; none is logged")
    func forward() throws {
        let live = try JumpFixture.plain().logged(1)
        let jumped = live.jumped(1, at: 300)
        #expect(jumped.order == ["1.1", "1.2", "0.2", "2.1", "2.2"])
        #expect(jumped.workoutSession.sets.map(\.planned) == live.workoutSession.sets
            .map(\.planned))
        #expect(jumped.workout == live.workout)
        #expect(jumped.setsTally.done == 1)
        #expect(jumped.setsTally.total == 6)
    }

    @Test("A jump back goes to the exercise's first set not done")
    func back() throws {
        let there = try JumpFixture.plain().logged(1).jumped(2, at: 200).logged(at: 300)
        #expect(there.jumped(0, at: 400).order == ["0.2", "1.1", "1.2", "2.2"])
    }

    @Test("A jump to the current exercise, a finished one, or one not there changes nothing")
    func refused() throws {
        let live = try JumpFixture.plain().logged(2)
        #expect(live.jumped(1, at: 300) == live)
        #expect(live.jumped(0, at: 300) == live)
        #expect(live.did(.jump(to: UUID()), at: 300) == live)
        let jumped = live.jumped(2, at: 300)
        #expect(jumped.jumped(2, at: 301) == jumped, "Heard twice")
        let all = live.logged(at: 300).logged(at: 400).logged(at: 500).logged(at: 600)
        #expect(all.isDone)
        #expect(all.jumped(0, at: 700) == all)
    }

    @Test("In a superset, each round starts from the member jumped to")
    func superset() throws {
        let live = try JumpFixture.superset()
        #expect(live.jumped(1, at: 5).order == ["1.1", "2.1", "1.2", "2.2", "0.1", "0.2"])
        #expect(live.jumped(2, at: 5).order == ["2.1", "1.1", "2.2", "1.2", "0.1", "0.2"])
    }

    @Test("Mid-round, a jump to the other member does its next set, then the ones left")
    func supersetMidRound() throws {
        // Bench done, push-up's first set logged, pull-up's up.
        let live = try JumpFixture.superset().logged(3)
        #expect(live.current == "2.1")
        #expect(live.jumped(1, at: 400).order == ["1.2", "2.1", "2.2"])
    }

    @Test("A jump out of a superset mid-round comes back to where it was")
    func outOfSuperset() throws {
        let live = try JumpFixture.superset().jumped(1, at: 5).logged(at: 100)
        #expect(live.current == "2.1")
        #expect(live.jumped(0, at: 200).order == ["0.1", "0.2", "2.1", "1.2", "2.2"])
    }

    @Test("A side logged stays logged, and the other comes when the exercise does")
    func sides() throws {
        let live = try JumpFixture.sides().logged(1)
        #expect(live.current == "0.1R")
        let jumped = live.jumped(1, at: 200)
        #expect(jumped.order == ["1.1", "1.2", "0.1R", "0.2L", "0.2R"])
        #expect(jumped.jumped(0, at: 300).order == ["0.1R", "0.2L", "0.2R", "1.1", "1.2"])
    }

    @Test("Both sides of the set jumped to come before its partner's set of an earlier round")
    func sidesTogether() throws {
        var workout = try Workout(exercises: [
            JumpFixture.row("Push-up"), JumpFixture.row("Bulgarian split squat"),
        ])
        workout.join(workout.exercises[0].id, .below)
        var live = JumpFixture.live(workout).jumped(1, at: 5)
        live = live.logged(at: 100).logged(at: 200)
        #expect(live.current == "0.1")
        #expect(live.jumped(1, at: 300).order == ["1.2L", "1.2R", "0.1", "0.2"])
    }

    @Test("Edits after a jump always leave a set up while one is left")
    func edits() throws {
        let jumped = try JumpFixture.plain().logged(1).jumped(1, at: 200)
        func edited(_ edit: (inout Workout) -> Void) -> LiveWorkout? {
            var workout = jumped.workout
            edit(&workout)
            return jumped.handling(.edited(workout), at: JumpFixture.at(300))
        }
        #expect(edited { $0.remove($0.exercises[1].id) }?.order == ["0.2", "1.1", "1.2"])
        #expect(edited { $0.exercises.swapAt(1, 2) }?.order == ["2.1", "2.2", "0.2", "1.1", "1.2"])
        #expect(edited { $0.exercises[1].plan.sets = 0 }?.order == ["0.2", "2.1", "2.2"])
        // Joined to the row below, it leads the superset's rounds.
        #expect(edited { $0.join($0.exercises[1].id, .below) }?.order
            == ["1.1", "2.1", "1.2", "2.2", "0.2"])
        let second = jumped.logged(at: 250)
        var fewer = second.workout
        fewer.exercises[1].plan.sets = 1
        #expect(second.handling(.edited(fewer), at: JumpFixture.at(300))?.current == "0.2")
    }

    @Test("Per side turned on or off after a jump keeps the set jumped to")
    func perSideSwitched() throws {
        let sided = try JumpFixture.sides().workout.exercises[0].exercise
        let jumped = try JumpFixture.plain().jumped(1, at: 5)
        var workout = jumped.workout
        let row = workout.exercises[1]
        workout.exercises[1] = WorkoutExercise(id: row.id, exercise: sided, plan: row.plan)
        let switched = try #require(jumped.handling(.edited(workout), at: JumpFixture.at(10)))
        #expect(switched.order.prefix(5) == ["1.1L", "1.1R", "1.2L", "1.2R", "0.1"])
        #expect(switched.handling(.edited(jumped.workout), at: JumpFixture.at(20))?
            .current == "1.1")
    }

    @Test("Once the workout has gone on, a set added to the exercise jumped to waits its turn")
    func jumpOver() throws {
        let finished = try JumpFixture.plain().jumped(1, at: 5).logged(at: 100).logged(at: 200)
        #expect(finished.current == "0.1")
        let on = finished.logged(at: 300)
        #expect(on.workoutSession.jump == nil)
        var workout = on.workout
        workout.exercises[1].plan.sets = 3
        #expect(on.handling(.edited(workout), at: JumpFixture.at(400))?.current == "0.2")
    }

    @Test("The key says it logs the last set only when none is left")
    func lastSet() throws {
        var live = try JumpFixture.plain().jumped(2, at: 5).logged(at: 100)
        #expect(live.current == "2.2")
        #expect(live.logText == "Log set")
        while live.setsTally.done < 5 {
            #expect(live.logText == "Log set")
            live = live.logged(at: 1000 + Double(live.setsTally.done) * 100)
        }
        #expect(live.current == "1.2")
        #expect(live.logText == "Log last set")
        #expect(live.currentSet.flatMap { live.follower(of: $0) } == .lastSet)
    }

    @Test("A set jumped away from loses its own numbers, and stands at its plan again")
    func ownNumbers() throws {
        let live = try JumpFixture.plain()
        let set = live.planned(0, 1)
        let changed = live.did(
            .change(set, to: SetNumbers(target: .reps(3), weight: nil), only: .target),
            at: 5,
        )
        #expect(changed.numbers(of: set)?.target == .reps(3))
        let back = changed.jumped(1, at: 10).jumped(0, at: 20)
        #expect(back.numbers(of: set) == live.numbers(of: set))
    }
}

/// What a jump does to the clock: a rest, a "Start in", a count, a pause.
@Suite("Jump and the clock")
struct JumpClockTests {
    @Test("A running rest runs on to the exercise jumped to, its end where it was")
    func duringRest() throws {
        let live = try JumpFixture.plain().logged(1).did(.extendRest(by: 15), at: 110)
        let rest = try #require(live.rest())
        let jumped = live.jumped(2, at: 120)
        let after = try #require(jumped.rest())
        #expect(jumped.rests(at: 120))
        #expect(after.next == jumped.planned(2, 1))
        #expect([after.startClock, after.endClock] == [rest.startClock, rest.endClock])
        #expect(jumped.workoutSession.count == nil)
    }

    @Test("A rest over, or one that never ran, is not begun by a jump")
    func restOver() throws {
        let over = try JumpFixture.plain().logged(1)
        #expect(!over.rests(at: 180))
        #expect(!over.jumped(1, at: 180).rests(at: 180))
        // Push-up leads straight to pull-up, with no rest; to bench it would rest.
        let member = try JumpFixture.superset().jumped(1, at: 5).logged(at: 100)
        #expect(!member.rests(at: 101))
        #expect(!member.jumped(0, at: 101).rests(at: 101))
        let side = try JumpFixture.sides().logged(1)
        #expect(!side.jumped(1, at: 101).rests(at: 101))
    }

    @Test("A jump within a skipped rest's hold drops the count begun for the set left")
    func skippedRest() throws {
        let skipped = try JumpFixture.superset().logged(1).did(.skipRest, at: 110)
        let jumped = skipped.jumped(2, at: 110.1)
        #expect(jumped.workoutSession.count == nil)
        let next = jumped.handling(.timePassed, at: JumpFixture.at(110.3))
        #expect(next?.workoutSession.count?.set == jumped.planned(2, 1))
    }

    @Test("A running \"Start in\" goes with the set left, and starts afresh when it is back")
    func duringStartIn() throws {
        let live = try #require(JumpFixture.plain().handling(.startLanded, at: JumpFixture.at(0)))
        #expect(live.workoutSession.count?.set == live.planned(0, 1))
        let jumped = live.jumped(1, at: 3)
        #expect(jumped.workoutSession.count == nil)
        let landed = try #require(jumped.handling(.startLanded, at: JumpFixture.at(3)))
        #expect(landed.workoutSession.count?.set == landed.planned(1, 1))
        // The workout's time still starts as the set does.
        #expect(landed.workoutSession.elapsed(at: JumpFixture.at(8)) == .zero)
        let lead = WatchFixture.lead
        #expect(landed.workoutSession.clock(at: JumpFixture.at(3 + lead)) == 0)
        let back = landed.jumped(0, at: 5).handling(.startLanded, at: JumpFixture.at(5))
        #expect(back?.workoutSession.clock(at: JumpFixture.at(5 + lead)) == 0)
    }

    @Test("A running count goes with the set left, unlogged, and starts whole when it is back")
    func duringCount() throws {
        let plank = try JumpFixture.plain().jumped(2, at: 5)
        let landed = try #require(plank.handling(.arrived, at: JumpFixture.at(5)))
        #expect(landed.timedSet?.startClock == 5 + WatchFixture.lead)
        let left = landed.jumped(0, at: 20)
        #expect(left.workoutSession.sets.isEmpty)
        #expect(left.timedSet == nil)
        let back = left.jumped(2, at: 25).handling(.arrived, at: JumpFixture.at(25))
        #expect(back?.timedSet?.startClock == 25 + WatchFixture.lead)
        #expect(back?.timedSet?.length == 30)
    }

    @Test("Paused, a jump stays paused, the rest held where it was")
    func paused() throws {
        let live = try JumpFixture.plain().logged(1).did(.pause, at: 110)
        let jumped = live.jumped(1, at: 500)
        #expect(jumped.workoutSession.isPaused)
        #expect(jumped.current == "1.1")
        let clock = jumped.workoutSession.clock(at: JumpFixture.at(500))
        #expect(jumped.rest()?.remaining(atClock: clock) == 50)
    }

    @Test("The exercise jumped to, finished, rests on its way back up the list")
    func restAfter() throws {
        let last = try JumpFixture.plain().jumped(1, at: 5).logged(at: 100)
        let set = try #require(last.currentSet)
        #expect(last.follower(of: set) == .rest(seconds: 60))
        let step = last.step(logging: set)
        #expect(step == .nextExercise(to: last.planned(0, 1), way: .back))
        let done = last.logged(at: 200)
        #expect(done.rests(after: set, leadingTo: step))
        #expect(done.rests(at: 210))
        #expect(LiveWorkoutPhase(resuming: done, at: JumpFixture.at(210)).resting?.isBack == true)
    }

    @Test("Back into a superset from another exercise holds no round of its own")
    func backIntoSuperset() throws {
        var workout = try JumpFixture.superset().workout
        workout.exercises.append(workout.exercises.removeFirst())
        let live = JumpFixture.live(workout).jumped(2, at: 5).logged(at: 100)
        #expect(live.step(logging: live.planned(2, 2))
            == .nextExercise(to: live.planned(0, 1), way: .back))
    }

    @Test("The Watch's page and the Lock Screen follow the jump")
    func elsewhere() throws {
        let jumped = try JumpFixture.plain().logged(1).jumped(1, at: 300)
        let face = try #require(jumped.watchFace(at: JumpFixture.at(300)))
        #expect(face.exercise == jumped.workout.exercises[1].id)
        let last = jumped.logged(at: 400).jumped(0, at: 700)
        #expect(last.current == "0.2")
        let ending = jumped.logged(at: 400)
        let set = try #require(ending.currentSet)
        #expect(ending.watchFace(at: JumpFixture.at(700))?.leavesBy == .loop)
        #expect(ending.activityNext(after: set, locale: Locale(identifier: "en_US"))?.text
            .contains("rest 1:00") == true)
        var noRest = ending
        noRest.workout.exercises[1].setRest(0)
        #expect(noRest.activityNext(after: set, locale: Locale(identifier: "en_US"))?.text
            .contains(noRest.workout.exercises[0].exercise.name) == true)
    }
}
