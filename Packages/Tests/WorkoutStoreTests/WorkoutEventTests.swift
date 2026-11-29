import Foundation
import Testing
@testable import WorkoutStore

/// The events with a rule of their own in `LiveWorkout.handling(_:at:)`: time passing, and an
/// edit. A tap is `applying(_:at:)`'s, held by its own tests and the walk.
@Suite("Workout event")
struct WorkoutEventTests {
    static let start = Date(timeIntervalSinceReferenceDate: 1000)

    static func started(_ workout: Workout) -> LiveWorkout {
        LiveWorkout(
            workout: workout,
            workoutSession: WorkoutSession(
                workoutID: workout.id,
                workoutName: "Test",
                startedAt: start,
            ),
        )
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
        #expect(logged.target == .time(seconds: 20))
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

    @Test("Caught up is time passing, then arriving")
    func caughtUpIsTimeThenArrival() throws {
        for (name, workout) in try SituationWalkTests.fixtures() {
            var live = Self.started(workout)
            for step in 0 ..< 6 {
                for seconds in [0.5, 30, 300] {
                    let now = live.workoutSession
                        .date(ofClock: live.workoutSession.clock(at: Self.start)
                            + seconds)
                    let events = live.handling(.timePassed, at: now)?.handling(.arrived, at: now)
                    #expect(
                        SituationWalkTests.Walk.isSame(
                            live.caughtUp(at: now),
                            events?.workoutSession,
                        ),
                        "\(name), step \(step), \(seconds) s on",
                    )
                }
                // On through the workout: landed, then each set logged once it is up.
                let now = live.workoutSession.date(ofClock: live.timedSet?.endClock ?? 10)
                live = try #require(live.handling(.arrived, at: now))
                if let set = live.currentSet {
                    live = try #require(live.handling(
                        .did(.log(set)),
                        at: now.addingTimeInterval(8),
                    ))
                }
            }
        }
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

        var asReps = live.workout
        asReps.exercises[0].plan.target = .reps(10)
        let dropped = try #require(live.handling(.edited(asReps), at: Self.start))
        #expect(dropped.workout == asReps)
        #expect(dropped.workoutSession.count == nil)
    }
}
