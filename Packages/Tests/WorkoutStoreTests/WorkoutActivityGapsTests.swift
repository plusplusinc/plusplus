import Foundation
import Testing
@testable import WorkoutRules

/// What's next with no rest after a set, a timed set run out with the app asleep, a rest before
/// another exercise, and the edges: a deleted exercise, unequal supersets, an hour-long set.
extension WorkoutActivityTests {
    static func row(
        _ id: String,
        sets: Int,
        _ target: SetTarget,
        rest: Int,
    ) throws -> WorkoutExercise {
        try WorkoutExercise(
            exercise: #require(Exercise.builtIn(id: id)),
            plan: ExercisePlan(sets: sets, target: target, rest: .byHand(seconds: rest)),
        )
    }

    @Test("With no rest after a set, what's next names the exercise that follows")
    func noRestNamesNextExercise() throws {
        let workout = try Workout(name: "Warm-up", exercises: [
            Self.row("barbell-bench-press", sets: 1, .reps(5), rest: 0),
            Self.row("overhead-press", sets: 2, .reps(8), rest: 60),
        ])
        let state = try Self.state(workout, sets: 0, then: WatchFixture.lead)
        #expect(state.line == "Barbell bench press")
        #expect(state.next?.whole == "next Overhead press")
    }

    @Test("With no rest between an exercise's sets, what's next is the next set's numbers")
    func noRestNamesNextSet() throws {
        let workout = try Workout(name: "Push", exercises: [
            Self.row("barbell-bench-press", sets: 3, .reps(5), rest: 0),
        ])
        let state = try Self.state(workout, sets: 0, then: WatchFixture.lead)
        #expect(state.next?.whole == "next 5 reps")
    }

    @Test("In a superset with no rest, a round's last member names the next round's first")
    func noRestNamesNextRound() throws {
        var workout = try Workout(name: "Upper", exercises: [
            Self.row("barbell-bench-press", sets: 2, .reps(5), rest: 0),
            Self.row("pull-up", sets: 2, .reps(5), rest: 0),
        ])
        workout.join(workout.exercises[0].id, .below)
        let state = try Self.state(workout, sets: 1, then: WatchFixture.lead)
        #expect(state.line == "Pull-up")
        #expect(state.next?.whole == "next Barbell bench press")
    }

    @Test("A timed set carries what follows its count, which changes the card at its end")
    func timedSetRunsOut() throws {
        let (live, now) = WatchFixture.timed.live
        let state = try Self.state(live, at: now)
        let timed = try #require(live.timedSet)
        let end = live.workoutSession.date(ofClock: timed.endClock)
        #expect(live.activityChange(after: now) == end)
        let ended = try #require(state.whenCountEnds.first)
        #expect(state.whenCountEnds.count == 1)
        #expect(ended.isResting)
        #expect(ended.count?.kind == .rest)
        #expect(ended.count?.start == end)
        #expect(ended.whenCountEnds.isEmpty)
        // What the app shows once it logs the set at its end, as time passing does.
        var settled = live
        settled.workoutSession = live.settlingTime(at: end + 0.5)
        #expect(try Self.state(settled, at: end + 0.5) == ended)
        // Run out with the screen not yet logging it, as with the phone locked, the same.
        #expect(try Self.state(live, at: end + 0.5) == ended)
        #expect(live.activityChange(after: end + 0.5) == settled.activityChange(after: end + 0.5))
    }

    @Test("A timed set's last carries \"Finish workout\"; paused, or run out, it carries nothing")
    func timedSetRunsOutEdges() throws {
        let workout = try Workout(name: "Core", exercises: [
            Self.row("plank", sets: 1, .time(seconds: 30), rest: 30),
        ])
        var (live, now) = WatchFixture.run(workout, sets: 0, then: 0)
        let start = try live.workoutSession.date(ofClock: #require(live.setCount).startClock)
        now = start + 5
        let last = try Self.state(live, at: now)
        #expect(last.whenCountEnds.first?.isFinishing == true)
        #expect(try Self.state(live, at: start + 31).whenCountEnds.isEmpty)
        #expect(live.activityChange(after: start + 31) == nil)
        live.workoutSession = live.workoutSession.pausing(at: now)
        #expect(try Self.state(live, at: now + 5).whenCountEnds.isEmpty)
    }

    @Test("A rest before another exercise names it with its numbers under it")
    func restBeforeExercise() throws {
        let state = try Self.state(.longNameNext)
        #expect(state.isResting)
        #expect(state.isRestBeforeExercise)
        #expect(state.line == "Single-arm dumbbell bench press")
        #expect(state.next == .named("Single-arm dumbbell bench press", detail: "8 reps 30 lb"))
        // Once up, the exercise's own what's next.
        #expect(state.nextOnceUp?.whole == "next rest 1:00")
    }

    @Test("A rest between an exercise's sets keeps its exercise")
    func restWithinExercise() throws {
        let between = try Self.state(.resting)
        #expect(!between.isRestBeforeExercise)
        #expect(between.next?.detail == nil)
        let set = try Self.state(.set)
        #expect(!set.isRestBeforeExercise)
    }

    @Test("A rest between a superset's rounds reads as one before another exercise, naming it")
    func restBetweenRounds() throws {
        let round = try Self.state(WatchFixture.supersetWorkout, sets: 2, then: 5)
        #expect(round.isResting)
        #expect(round.isRestBeforeExercise)
        #expect(round.line == "Push-up")
        #expect(round.next == .named("Push-up", detail: "12 reps"))
    }

    @Test("Deleting the exercise logged last, Finish workout keeps the bars of the one before")
    func finishAfterDeletingLast() throws {
        var (live, now) = WatchFixture.allLogged.live
        let last = try #require(live.workoutSession.sets.last).planned.row
        live.workout.exercises.removeAll { $0.id == last }
        let state = try Self.state(live, at: now)
        #expect(state.isFinishing)
        #expect(!state.bars.isEmpty)
        #expect(state.bars.allSatisfy { $0.allSatisfy { $0 == .done } })
    }

    @Test("In a superset of unequal sets, the card rests only where the workout screen does")
    func unequalSupersetRest() throws {
        var workout = try Workout(name: "Upper", exercises: [
            Self.row("barbell-bench-press", sets: 1, .reps(5), rest: 45),
            Self.row("pull-up", sets: 3, .reps(5), rest: 45),
        ])
        workout.join(workout.exercises[0].id, .below)
        // Bench's only set, then pull-up's first two: from then on pull-up runs alone.
        for logged in 1 ... 3 {
            let (live, now) = WatchFixture.run(workout, sets: logged, then: 0)
            let set = try #require(live.workoutSession.sets.last).planned
            let promised = live.restLength(after: set, leadingTo: live.step(logging: set))
            let state = try Self.state(live, at: now)
            #expect(state.isResting == (promised > 0), "after \(logged) sets")
        }
    }

    @Test("A timed set of an hour reads with its hours")
    func hourLongSet() throws {
        let workout = try Workout(name: "Long", exercises: [
            Self.row("plank", sets: 2, .time(seconds: 3600), rest: 30),
        ])
        let state = try Self.state(workout, sets: 0, then: 0)
        #expect(Self.figures(state) == ["1:00:00|"])
    }

    @Test("Its encoded value with what follows a timed set stays under ActivityKit's 4 KB")
    func sizeWithCountEnd() throws {
        let state = try Self.state(.timed)
        #expect(!state.whenCountEnds.isEmpty)
        let data = try JSONEncoder().encode(state)
        #expect(data.count < 2048)
    }

    @Test("Hundred-letter names, twenty sets a side, a superset, and a heart rate fit in 4 KB")
    func sizeWithLongNamesAndManySets() throws {
        let name = String(repeating: "Single-arm ", count: 9) + "press"
        let long = ["created:one", "created:two"].map { id in
            WorkoutExercise(
                exercise: Exercise(created: CreatedExercise(
                    id: id,
                    name: name,
                    muscleGroups: [.chest],
                    equipment: [.dumbbells],
                    isPerSide: true,
                    createdAt: WatchFixture.start,
                )),
                plan: ExercisePlan(
                    sets: 20,
                    target: .time(seconds: 60),
                    rest: .byHand(seconds: 90),
                ),
            )
        }
        var workout = Workout(name: "Long", exercises: long)
        workout.join(workout.exercises[0].id, .below)
        // Each side of each member, so one leads into the rest that names an exercise twice.
        for logged in 0 ... 3 {
            var (live, now) = WatchFixture.run(workout, sets: logged, then: 0)
            if let rest = live.rest() {
                now = live.workoutSession.date(ofClock: rest.leaveClock) + 0.5
            }
            live.workoutSession = live.beginningCount(at: now)
            now = try live.workoutSession.date(ofClock: #require(live.timedSet).startClock) + 5
            let state = try #require(live.activityState(
                at: now,
                heartRate: HeartRate(beatsPerMinute: 224, at: now),
                locale: Self.locale,
            ))
            #expect(state.line.count >= 100)
            #expect(state.bars.joined().count == 40)
            #expect(state.heartRate == 224)
            // The nested value is the long name and all its bars over again.
            #expect(state.whenCountEnds.first?.line == name)
            #expect(try JSONEncoder().encode(state).count < 4096, "after \(logged) sets")
        }
    }
}
