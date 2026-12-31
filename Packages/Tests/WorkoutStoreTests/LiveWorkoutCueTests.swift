import Foundation
import Testing
@testable import WorkoutRules

/// What VoiceOver is told as a workout moves (`LiveWorkoutCue`): one line for each moment something
/// becomes yours to do, none for what you just did yourself, and after time away only what is up
/// now, once.
@Suite("Workout cue")
struct LiveWorkoutCueTests {
    /// A workout walked through the events the screen sends, on the workout's clock.
    struct Walk {
        var live: LiveWorkout
        var clock: Double = 0

        init(_ workout: Workout) throws {
            live = try #require(LiveWorkoutSituationTests.started(workout)
                .handling(.startLanded, at: LiveWorkoutSituationTests.start))
        }

        func date(_ clock: Double) -> Date {
            live.workoutSession.date(ofClock: clock)
        }

        func current() throws -> PlannedSet {
            try #require(live.currentSet)
        }

        /// Sends `event` at `clock`.
        mutating func send(_ event: LiveWorkoutEvent, atClock clock: Double) throws {
            self.clock = clock
            live = try #require(live.handling(event, at: date(clock)))
        }

        /// Logs the current set at `clock` by the key, and says the line for it.
        mutating func log(atClock clock: Double) throws -> LiveWorkoutCue? {
            let set = try current()
            try send(.did(.log(set)), atClock: clock)
            return live.cue(for: .logged(set, byTime: false), at: date(clock))
        }

        /// The current timed set's count runs out, noticed at its end, and the line for it.
        mutating func runOut() throws -> LiveWorkoutCue? {
            let timed = try #require(live.timedSet)
            let set = timed.set
            try send(.did(.log(set)), atClock: timed.endClock)
            return live.cue(for: .logged(set, byTime: true), at: date(clock))
        }

        /// The rest runs to where the screen moves on, which begins the next set's count, and
        /// the line for it.
        mutating func restEnds() throws -> LiveWorkoutCue? {
            let leave = try #require(live.rest()?.leaveClock)
            try send(.arrived, atClock: leave)
            return live.cue(for: .restEnded, at: date(clock))
        }

        /// The screen comes to rest on the set, beginning its "Start in" where Start's landing
        /// has not; then it runs out.
        mutating func startInRunsOut() throws -> LiveWorkoutCue? {
            if live.setCount == nil {
                try send(.arrived, atClock: clock + 1)
            }
            let count = try #require(live.setCount)
            clock = max(clock, count.startClock)
            return live.cue(for: .countBegan, at: date(clock))
        }
    }

    /// Push-ups, 2 sets resting 60 s; a plank, 2 × 30 s resting none; a dumbbell row, 1 set a
    /// side at a time.
    static func workout() throws -> Workout {
        var push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 2 }
        push.setRest(60)
        var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 2 }
        plank.plan.target = .time(seconds: 30)
        plank.setRest(0)
        var row = try WorkoutExercise.builtIn("Dumbbell row") { $0.sets = 1 }
        row.setRest(0)
        return Workout(exercises: [push, plank, row])
    }

    @Test("""
    Through a workout, each moment that hands you something gives one line: Start, "Start in" \
    running out, a log into a rest, Skip rest, a rest's end, a count running out, the next \
    exercise, a set's other side, and the last set
    """)
    func walk() throws {
        let workout = try Self.workout()
        let (push, plank, row) = (workout.exercises[0], workout.exercises[1], workout.exercises[2])
        var walk = try Walk(workout)
        // Start lands on the first set, then its "Start in" runs out.
        #expect(try walk.live.cue(for: .startLanded, at: walk.date(0)) == .set(walk.current()))
        #expect(try walk.startInRunsOut() == .go)

        // Logged by the key into a rest, then Skip rest: the rest, then the set it led to.
        #expect(try walk.log(atClock: 20) == .rest(seconds: 60))
        try walk.send(.did(.skipRest), atClock: 30)
        #expect(try walk.restEnds() == .set(PlannedSet(row: push.id, round: 2, side: nil)))

        // Into the rest before the plank, run out: the plank's first set, then "Go".
        #expect(try walk.log(atClock: 60) == .rest(seconds: 60))
        #expect(try walk.restEnds() == .set(PlannedSet(row: plank.id, round: 1, side: nil)))
        #expect(try walk.startInRunsOut() == .go)

        // The plank's count runs out: logged, and its next set, which counts by itself.
        let second = PlannedSet(row: plank.id, round: 2, side: nil)
        #expect(try walk.runOut() == .logged(then: .set(second)))

        // "Log early" by the key, on to another exercise: the row's left side.
        try walk.send(.arrived, atClock: walk.clock + 0.1)
        let left = PlannedSet(row: row.id, round: 1, side: .left)
        #expect(try walk.log(atClock: walk.clock + 10) == .set(left))

        // The left side by the key: the right side, which comes with a "Start in".
        #expect(try walk.startInRunsOut() == .go)
        #expect(try walk.log(atClock: walk.clock + 20) == .set(
            PlannedSet(row: row.id, round: 1, side: .right),
        ))

        // The last set: Finish workout.
        #expect(try walk.startInRunsOut() == .go)
        #expect(try walk.log(atClock: walk.clock + 20) == .finish)
    }

    @Test("A log by the key with the same exercise's next set up and no \"Start in\" says nothing")
    func sameExerciseSaysNothing() throws {
        var push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 2 }
        push.setRest(0)
        var walk = try Walk(Workout(exercises: [push]))
        _ = try walk.startInRunsOut()
        #expect(try walk.log(atClock: walk.clock + 20) == nil)
        #expect(try walk.log(atClock: walk.clock + 20) == .finish)
    }

    @Test("""
    A count running out on the last set, or into a rest, says it is logged and what follows, in \
    one line
    """)
    func runOutOneLine() throws {
        var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 2 }
        plank.plan.target = .time(seconds: 30)
        plank.setRest(45)
        var walk = try Walk(Workout(exercises: [plank]))
        _ = try walk.startInRunsOut()
        #expect(try walk.runOut() == .logged(then: .rest(seconds: 45)))
        _ = try walk.restEnds()
        #expect(try walk.runOut() == .logged(then: .finish))

        let english = Locale(identifier: "en_US")
        let words = LiveWorkoutCue.logged(then: .rest(seconds: 45))
            .text(label: { _ in "" }, locale: english)
        #expect(words == "Logged. Rest, 45 seconds")
        let alone = LiveWorkoutCue.logged(then: nil).text(label: { _ in "" }, locale: english)
        #expect(alone == "Logged")
    }

    @Test("\"Log early\" with the same exercise's timed set next says it, as its \"Start in\" runs")
    func logEarlyTimed() throws {
        var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 2 }
        plank.plan.target = .time(seconds: 30)
        plank.setRest(0)
        var walk = try Walk(Workout(exercises: [plank]))
        _ = try walk.startInRunsOut()
        #expect(try walk.log(atClock: walk.clock + 10) == .set(
            PlannedSet(row: plank.id, round: 2, side: nil),
        ))
    }

    @Test(
        "In a superset, each member comes up by name, and the round's rest leads to the next round",
    )
    func superset() throws {
        var bench = try WorkoutExercise.builtIn("Dumbbell bench press") { $0.sets = 2 }
        bench.setRest(90)
        var row = try WorkoutExercise.builtIn("Dumbbell row") { $0.sets = 2 }
        row.setRest(90)
        var workout = Workout(exercises: [bench, row])
        workout.join(workout.exercises[0].id, .below)
        let rest = try #require(workout.restAfterRound(of: bench.id))
        var walk = try Walk(workout)
        _ = try walk.startInRunsOut()
        #expect(try walk.log(atClock: walk.clock + 20) == .set(
            PlannedSet(row: row.id, round: 1, side: .left),
        ))
        _ = try walk.startInRunsOut()
        _ = try walk.log(atClock: walk.clock + 20)
        _ = try walk.startInRunsOut()
        // The round's last member: the round's rest, then the first member's next round.
        #expect(try walk.log(atClock: walk.clock + 20) == .rest(seconds: rest))
        #expect(try walk.restEnds() == .set(PlannedSet(row: bench.id, round: 2, side: nil)))
    }

    @Test("""
    What is up now catches up first: a count run out and its rest over give the set after them, \
    and a rest running gives its time left
    """)
    func upNow() throws {
        var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 2 }
        plank.plan.target = .time(seconds: 30)
        plank.setRest(60)
        var walk = try Walk(Workout(exercises: [plank]))
        _ = try walk.startInRunsOut()
        let end = try #require(walk.live.timedSet?.endClock)
        let next = PlannedSet(row: plank.id, round: 2, side: nil)
        #expect(walk.live.upNow(at: walk.date(end + 20)) == .rest(seconds: 40))
        #expect(walk.live.upNow(at: walk.date(end + 300)) == .set(next))
        #expect(!walk.live.isLate(due: end, at: walk.date(end + 0.5)))
        #expect(walk.live.isLate(due: end, at: walk.date(end + 300)))
    }

    @Test("""
    A rest that ends under a held exercise is said once, at the release, as the set the screen \
    moves to: a timed set opens on a fresh "Start in", nothing run out or logged under the hold
    """)
    func restEndsUnderAHold() throws {
        var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 2 }
        plank.plan.target = .time(seconds: 30)
        plank.setRest(60)
        var walk = try Walk(Workout(exercises: [plank]))
        _ = try walk.startInRunsOut()
        #expect(try walk.runOut() == .logged(then: .rest(seconds: 60)))
        let leave = try #require(walk.live.rest()?.leaveClock)
        // Held 40 s past the rest's end, longer than the set's own 30 s: the screen ends the rest
        // at the release (`WorkoutScreen.endRest()`), which begins the count.
        let release = leave + 40
        try walk.send(.arrived, atClock: release)
        let next = PlannedSet(row: plank.id, round: 2, side: nil)
        #expect(walk.live.workoutSession.sets.count == 1, "Nothing logged under the hold")
        #expect(try #require(walk.live.setCount).startClock > release, "A fresh \"Start in\"")
        let onTime = walk.live.cue(for: .restEnded, at: walk.date(release))
        let upNow = walk.live.upNow(at: walk.date(release))
        #expect(onTime == .set(next))
        #expect(upNow == .set(next))
        // Noticed late against the rest's own end, the gate says what is up now: the same line,
        // once.
        #expect(walk.live.isLate(due: leave, at: walk.date(release)))
        var gate = CueGate()
        #expect(gate.pass(onTime, isActive: true, isLate: true) { upNow } == .set(next))
    }

    @Test("""
    Away from the front nothing is said, and back, what is up now, once, however many moments \
    passed
    """)
    func awayAndBack() {
        let set = PlannedSet(row: UUID(), round: 2, side: nil)
        var gate = CueGate()
        #expect(gate.pass(.go, isActive: true, isLate: false) { .finish } == .go)
        #expect(gate.comesBack { .set(set) } == nil, "Nothing missed, nothing said on return")

        // Locked through a rest's end and a "Start in"'s: silent, then one line on return.
        #expect(gate.pass(.set(set), isActive: false, isLate: false) { .set(set) } == nil)
        #expect(gate.pass(.go, isActive: false, isLate: false) { .set(set) } == nil)
        #expect(gate.comesBack { .set(set) } == .set(set))
        #expect(gate.comesBack { .set(set) } == nil)
        // A sleep waking late on the return says what is up now in its place, never twice.
        #expect(gate.pass(.go, isActive: true, isLate: true) { .set(set) } == nil)
        #expect(gate.pass(.logged(then: nil), isActive: true, isLate: true) { .finish } == .finish)
        #expect(gate.pass(.set(set), isActive: true, isLate: true) { .finish } == nil)
        // Away again before anything changes what is up: the return says it again.
        #expect(gate.pass(.go, isActive: false, isLate: false) { .finish } == nil)
        #expect(gate.comesBack { .finish } == .finish)
        // A moment on time is said, as ever.
        #expect(gate.pass(.go, isActive: true, isLate: false) { .finish } == .go)
    }
}
