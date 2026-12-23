import Foundation
import Testing
@testable import WorkoutStore

/// A rest over stays over through an edit to the plan (`WorkoutEvent.edited`): up on a set, or
/// coming up to one, an edit that would make the rest after the last set logged longer than the
/// time since never brings it back, on the phone, the Watch, or the Lock Screen card. One made
/// while the rest runs still changes it.
@Suite("Ended rest")
struct EndedRestTests {
    static let start = WorkoutSituationTests.start

    /// `workout` landed at Start, its first set logged at clock 10.
    static func loggedFirst(_ workout: Workout) throws -> LiveWorkout {
        let landed = try #require(WorkoutSituationTests.started(workout)
            .handling(.startLanded, at: start))
        let first = try #require(landed.currentSet)
        return try #require(landed.handling(.did(.log(first)), at: landed.at(clock: 10)))
    }

    /// Barbell row, 3 sets of 6, its rest automatic.
    static func barbellRow() throws -> WorkoutExercise {
        try WorkoutExercise.builtIn("Barbell row") { plan in
            plan.sets = 3
            plan.target = .reps(6)
        }
    }

    /// An edit to a workout with its first set logged: the workout, and what the edit makes of
    /// its plan.
    struct Edit {
        let name: String
        let workout: Workout
        let edit: (inout Workout) -> Void
    }

    /// Each edit the audit of 2026-12-22 found bringing a rest back.
    static func edits() throws -> [Edit] {
        let row = try Self.barbellRow()
        var push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 3 }
        push.setRest(30)
        var superset = try Workout(exercises: [
            WorkoutExercise.builtIn("Dumbbell bench press") { $0.sets = 2 },
            WorkoutExercise.builtIn("Barbell row") { $0.sets = 2 },
        ])
        superset.join(superset.exercises[0].id, .below)
        superset.setRestAfterRound(120, of: superset.exercises[0].id)
        var still = try WorkoutExercise.builtIn("Push-up") { $0.sets = 3 }
        still.setRest(0)
        return [
            Edit(name: "reps stepped", workout: Workout(exercises: [row])) {
                $0.exercises[0].step(.target, by: .down)
            },
            Edit(name: "rest raised", workout: Workout(exercises: [push])) {
                $0.exercises[0].setRest(120)
            },
            Edit(name: "row removed", workout: superset) {
                $0.remove($0.exercises[1].id)
            },
            Edit(name: "superset left", workout: superset) {
                $0.leaveSuperset($0.exercises[1].id)
            },
            Edit(name: "row moved", workout: superset) {
                $0.move($0.exercises[0].id, to: .end)
            },
            Edit(name: "rest raised from none", workout: Workout(exercises: [still])) {
                $0.exercises[0].setRest(120)
            },
        ]
    }

    @Test("""
    After each edit, the workout stays on the set it was on, on the phone, the Watch, and the \
    Lock Screen card, and a relaunch opens on it
    """)
    func editKeepsRestOver() throws {
        for edit in try Self.edits() {
            let live = try Self.loggedFirst(edit.workout)
            let leave = live.rest()?.leaveClock ?? 10
            let now = live.at(clock: max(leave, 10) + 5)
            var edited = live.workout
            edit.edit(&edited)
            // The plan as edited would run the rest again, read on today's stored session.
            let unkept = LiveWorkout(workout: edited, workoutSession: live.workoutSession)
            guard case .resting = unkept.situation(at: now) else {
                Issue.record("\(edit.name): the edit brings no rest back")
                continue
            }
            if case .resting = live.situation(at: now) {
                Issue.record("\(edit.name): resting before the edit")
            }
            let after = try #require(live.handling(.edited(edited), at: now))
            for moment in [now, now.addingTimeInterval(1), now.addingTimeInterval(300)] {
                let situation = after.situation(at: moment)
                if case .resting = situation {
                    Issue.record("\(edit.name): resting after the edit")
                }
                if case .rest = after.watchFace(at: moment)?.key {
                    Issue.record("\(edit.name): the Watch rests")
                }
                #expect(after.activityState(at: moment)?.isResting == false, "\(edit.name)")
                #expect(WorkoutPhase(resuming: after, at: moment).resting == nil, "\(edit.name)")
            }
            #expect(after.currentSet == unkept.currentSet, "\(edit.name)")
        }
    }

    @Test("Stepping Barbell row's reps from 6 to 5 on set 2 keeps the set up, its key Log set")
    func repsStepped() throws {
        let row = try Self.barbellRow()
        let live = try Self.loggedFirst(Workout(exercises: [row]))
        let set = try #require(live.currentSet)
        let rest = try #require(live.rest())
        let now = live.at(clock: rest.leaveClock + 5)
        #expect(live.situation(at: now) == .doing(set, nil))
        var edited = live.workout
        edited.exercises[0].step(.target, by: .down)
        #expect(edited.exercises[0].rest > rest.length)
        let after = try #require(live.handling(.edited(edited), at: now))
        #expect(after.situation(at: now) == .doing(set, nil))
        #expect(after.rest()?.length == rest.length)
        #expect(after.rest()?.leaveClock == rest.leaveClock)
        guard case .log = after.watchFace(at: now)?.key else {
            Issue.record("the Watch's key is \(String(describing: after.watchFace(at: now)?.key))")
            return
        }
    }

    @Test("A rest raised from none a moment after the log gives that set no rest, not a 0:00")
    func raisedFromNoneJustAfterLog() throws {
        var push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 3 }
        push.setRest(0)
        let live = try Self.loggedFirst(Workout(exercises: [push]))
        let set = try #require(live.currentSet)
        let now = live.at(clock: 10.3)
        var raised = live.workout
        raised.exercises[0].setRest(120)
        let after = try #require(live.handling(.edited(raised), at: now))
        #expect(after.situation(at: now) == .doing(set, nil))
        #expect(after.rest()?.isOver(atClock: 10) == true)
        // Nothing left to skip or lengthen.
        #expect(after.applying(.skipRest, at: now) == after.workoutSession)
        #expect(after.applying(.extendRest(by: 15), at: now) == after.workoutSession)
    }

    @Test("A plank's time raised while set 2 counts keeps the count, not a rest")
    func timeRaisedMidCount() throws {
        var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 2 }
        plank.plan.target = .time(seconds: 30)
        let landed = try #require(WorkoutSituationTests.started(Workout(exercises: [plank]))
            .handling(.startLanded, at: Self.start))
        let first = try #require(landed.currentSet)
        let logged = try #require(landed.handling(.did(.log(first)), at: landed.at(clock: 10)))
        let rest = try #require(logged.rest())
        let over = logged.at(clock: rest.leaveClock)
        let counting = try #require(logged.handling(.timePassed, at: over))
        let count = try #require(counting.timedSet)
        let now = counting.at(clock: count.startClock + 3)
        guard case .doing(_, .some) = counting.situation(at: now) else {
            Issue.record("not counting: \(counting.situation(at: now))")
            return
        }
        var edited = counting.workout
        edited.exercises[0].plan.target = .time(seconds: 60)
        let unkept = LiveWorkout(workout: edited, workoutSession: counting.workoutSession)
        guard case .resting = unkept.situation(at: now) else {
            Issue.record("the edit brings no rest back")
            return
        }
        let after = try #require(counting.handling(.edited(edited), at: now))
        guard case let .doing(set, timed?) = after.situation(at: now) else {
            Issue.record("not counting: \(after.situation(at: now))")
            return
        }
        #expect(set == count.set)
        #expect(timed.length == 60)
        #expect(timed.startClock == count.startClock)
    }

    @Test("An edit while the rest runs still changes that rest")
    func runningRestChanges() throws {
        var push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 3 }
        push.setRest(30)
        let live = try Self.loggedFirst(Workout(exercises: [push]))
        let now = live.at(clock: 20)
        var edited = live.workout
        edited.exercises[0].setRest(60)
        let after = try #require(live.handling(.edited(edited), at: now))
        guard case let .resting(rest) = after.situation(at: now) else {
            Issue.record("not resting: \(after.situation(at: now))")
            return
        }
        #expect(rest.length == 60)
        #expect(rest.endClock == 70)
    }

    @Test("""
    A pause around the edit holds it: paused after the rest, edited, resumed, the set stays up; \
    paused in the rest, edited, resumed, the rest runs on at its new length
    """)
    func pauseAroundEdit() throws {
        var push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 3 }
        push.setRest(30)
        let live = try Self.loggedFirst(Workout(exercises: [push]))
        let set = try #require(live.currentSet)
        var raised = live.workout
        raised.exercises[0].setRest(120)

        let pausedAt = live.at(clock: 50)
        let paused = try #require(live.handling(.did(.pause), at: pausedAt))
        let edited = try #require(paused.handling(
            .edited(raised),
            at: pausedAt.addingTimeInterval(30),
        ))
        #expect(edited.situation(at: pausedAt.addingTimeInterval(30)) == .doing(set, nil))
        let resumeAt = pausedAt.addingTimeInterval(60)
        let resumed = try #require(edited.handling(.did(.resume), at: resumeAt))
        for later in [0.0, 1, 60] {
            #expect(resumed.situation(at: resumeAt.addingTimeInterval(later)) == .doing(set, nil))
        }

        let restPausedAt = live.at(clock: 20)
        let restPaused = try #require(live.handling(.did(.pause), at: restPausedAt))
        let restEdited = try #require(restPaused.handling(
            .edited(raised),
            at: restPausedAt.addingTimeInterval(30),
        ))
        let restResumed = try #require(restEdited.handling(
            .did(.resume),
            at: restPausedAt.addingTimeInterval(60),
        ))
        guard case let .resting(rest) = restResumed
            .situation(at: restPausedAt.addingTimeInterval(61))
        else {
            Issue.record("not resting after the resume")
            return
        }
        #expect(rest.length == 120)
        #expect(rest.endClock == 130)
    }
}

extension LiveWorkout {
    fileprivate func at(clock: Double) -> Date {
        workoutSession.date(ofClock: clock)
    }
}
