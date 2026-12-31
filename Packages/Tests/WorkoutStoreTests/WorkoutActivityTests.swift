import Foundation
import Testing
@testable import WorkoutRules

/// The Live Activity's value, read from the Watch's fixtures, in US English.
@Suite("Workout activity")
struct WorkoutActivityTests {
    static let locale = Locale(identifier: "en_US")

    static func state(_ live: LiveWorkout, at now: Date) throws -> WorkoutActivityState {
        try #require(live.activityState(at: now, locale: locale))
    }

    static func state(_ fixture: WatchFixture) throws -> WorkoutActivityState {
        let (live, now) = fixture.live
        return try state(live, at: now)
    }

    static func state(_ workout: Workout, sets: Int, then: Double) throws -> WorkoutActivityState {
        let (live, now) = WatchFixture.run(workout, sets: sets, then: then)
        return try state(live, at: now)
    }

    static func figures(_ state: WorkoutActivityState) -> [String] {
        state.figures.map { "\($0.number)|\($0.unit)" }
    }

    @Test("A set to do names it with its numbers apart from their units, its bar green, no count")
    func setToDo() throws {
        let state = try Self.state(.set)
        #expect(state.line == "Barbell bench press")
        #expect(Self.figures(state) == ["5|reps", "45|lb"])
        #expect(state.bars == [[.current], [.toDo], [.toDo]])
        #expect(state.place == .init(word: "Set", number: 1, total: 3))
        #expect(state.side == nil)
        #expect(state.next?.whole == "next rest 1:00")
        #expect(state.count == nil)
        #expect(state.startInEnd == nil)
        #expect(!state.isResting)
        #expect(!state.isPaused)
        #expect(!state.isFinishing)
    }

    /// A locked phone showed a set's other side, and the superset's next, as up at once.
    @Test("\"Start in\" runs before a set of reps: its other side, and a superset's next")
    func countingInToReps() throws {
        let squat = try WorkoutExercise.builtIn("Bulgarian split squat") { $0.sets = 2 }
        var workout = try Workout(exercises: [squat, .builtIn("Push-up") { $0.sets = 2 }])
        workout.join(squat.id, .below)
        // Left logged, the right side is up; both logged, the push-up is.
        for (logged, seconds) in [(1, LiveWorkout.startInSides), (2, LiveWorkout.startIn)] {
            var (live, now) = WatchFixture.run(workout, sets: logged, then: 0)
            live.workoutSession = live.beginningCount(at: now)
            let state = try Self.state(live, at: now)
            #expect(state.count == nil)
            #expect(Self.figures(state).first == "10|reps")
            let end = try #require(state.startInEnd, "After \(logged) logged")
            #expect(abs(end.timeIntervalSince(now) - Double(seconds)) <= 0.5)
            #expect(live.activityChange(after: now) == end + LiveWorkout.startInHold)
            #expect(state.drawn(isStale: true).startInEnd == nil, "Gone as the set begins")
        }
    }

    @Test("Resting names the next set already, with the rest running to its real end")
    func resting() throws {
        let (live, now) = WatchFixture.resting.live
        let state = try Self.state(live, at: now)
        #expect(state.line == "Barbell bench press")
        #expect(state.place == .init(word: "Set", number: 2, total: 3))
        #expect(Self.figures(state) == ["5|reps", "45|lb"])
        #expect(state.bars == [[.done], [.toDo], [.toDo]])
        #expect(state.isResting)
        let count = try #require(state.count)
        #expect(count.kind == .rest)
        #expect(count.runs)
        #expect(count.end.timeIntervalSince(count.start) == 60)
        #expect(abs(count.end.timeIntervalSince(now) - 28) < 0.01)
    }

    @Test("A rest's value holds from its start to past 0:00, so the asleep card is right")
    func restNeedsNoUpdate() throws {
        let early = try Self.state(WatchFixture.benchWorkout, sets: 1, then: 2)
        let ranOut = try Self.state(WatchFixture.benchWorkout, sets: 1, then: 60.5)
        #expect(early == ranOut)
    }

    @Test("Before a timed set, its own count holds whole until \"Start in\" ends, then runs")
    func startInBeforeTimedSet() throws {
        let (live, now) = WatchFixture.run(WatchFixture.plankWorkout, sets: 0, then: 0)
        let state = try Self.state(live, at: now)
        #expect(state.line == "Plank")
        #expect(Self.figures(state) == ["1:00|"])
        let count = try #require(state.count)
        #expect(count.kind == .timedSet)
        #expect(count.runs)
        #expect(count.end.timeIntervalSince(count.start) == 60)
        let startInEnd = try #require(state.startInEnd)
        #expect(startInEnd > now)
        #expect(count.start.timeIntervalSince(startInEnd) == LiveWorkout.startInHold)
    }

    @Test("A timed set up with no count begun holds its count whole, the same at every update")
    func timedSetComingUp() throws {
        var (live, now) = WatchFixture.run(WatchFixture.plankWorkout, sets: 0, then: 0)
        live.workoutSession.count = nil
        let state = try Self.state(live, at: now)
        let count = try #require(state.count)
        #expect(count.held == 60)
        #expect(count.end.timeIntervalSince(count.start) == 60)
        #expect(state.startInEnd == nil)
        #expect(try Self.state(live, at: now + 30) == state)
    }

    @Test("A timed set's count runs to its end")
    func timedSet() throws {
        let (live, now) = WatchFixture.timed.live
        let state = try Self.state(live, at: now)
        let count = try #require(state.count)
        #expect(count.kind == .timedSet)
        #expect(count.runs)
        #expect(state.startInEnd == nil)
        let left = try #require(live.timedSet)
            .remaining(atClock: live.workoutSession.clock(at: now))
        #expect(left > 0 && left < 60)
        #expect(abs(count.end.timeIntervalSince(now) - left) < 0.01)
    }

    @Test("Paused mid-rest, the count holds the seconds it had, and the time holds")
    func pausedMidRest() throws {
        let state = try Self.state(.longNamePausedRest)
        #expect(state.isPaused)
        #expect(state.isResting)
        let count = try #require(state.count)
        #expect(!count.runs)
        #expect(count.held == 50)
        #expect(state.heldTime > 0)
    }

    @Test("A set done a side at a time names its side and draws a pair of bars a set")
    func perSide() throws {
        let state = try Self.state(.longName)
        #expect(state.line == "Single-arm dumbbell bench press")
        #expect(Self.figures(state) == ["8|reps", "30|lb"])
        #expect(state.place == .init(word: "Set", number: 2, total: 3))
        #expect(state.side == "Left")
        // From the first side, what follows the set's last side, as the screen keeps its room.
        #expect(state.next?.whole == "next rest 1:00")
        #expect(state.bars == [[.done, .done], [.current, .toDo], [.toDo, .toDo]])
    }

    @Test("In a superset's round, what's next names the member that follows, then the round's rest")
    func supersetRound() throws {
        let first = try Self.state(WatchFixture.supersetWorkout, sets: 0, then: WatchFixture.lead)
        #expect(first.line == "Push-up")
        #expect(first.place == .init(word: "Round", number: 1, total: 3))
        #expect(first.next?.whole == "next Pull-up")
        let second = try Self.state(WatchFixture.supersetWorkout, sets: 1, then: WatchFixture.lead)
        #expect(second.line == "Pull-up")
        #expect(second.place == .init(word: "Round", number: 1, total: 3))
        #expect(second.next?.whole == "next rest 0:30")
    }

    @Test("A superset member's first side names the member that follows its last side")
    func supersetFirstSide() throws {
        var workout = try Workout(name: "Pull", exercises: [
            WorkoutExercise(
                exercise: #require(Exercise.builtIn(id: "dumbbell-row")),
                plan: ExercisePlan(sets: 2, target: .reps(10), rest: .byHand(seconds: 60)),
            ),
            WorkoutExercise(
                exercise: #require(Exercise.builtIn(id: "pull-up")),
                plan: ExercisePlan(sets: 2, target: .reps(5), rest: .byHand(seconds: 60)),
            ),
        ])
        workout.join(workout.exercises[0].id, .below)
        let state = try Self.state(workout, sets: 0, then: WatchFixture.lead)
        #expect(state.line == "Dumbbell row")
        #expect(state.side == "Left")
        #expect(state.next?.whole == "next Pull-up")
    }

    @Test("The workout's last set says \"last set\", as the workout screen's caption does")
    func lastSetNext() throws {
        let state = try Self.state(WatchFixture.pushDayWorkout, sets: 8, then: 70)
        #expect(state.line == "Pull-up")
        #expect(state.place == .init(word: "Set", number: 3, total: 3))
        #expect(state.next == .init(label: nil, text: "last set"))
    }

    @Test("An exercise's last set says the rest before the next one, never its name")
    func exerciseLastSetNext() throws {
        let state = try Self.state(WatchFixture.pushDayWorkout, sets: 2, then: 70)
        #expect(state.place == .init(word: "Set", number: 3, total: 3))
        #expect(state.next?.whole == "next rest 1:00")
    }

    @Test("Resting, what's next is the set's numbers, and its own once the rest moves on")
    func restingNext() throws {
        let state = try Self.state(.resting)
        #expect(state.next?.whole == "next 5 reps 45 lb")
        #expect(state.nextOnceUp?.whole == "next rest 1:00")
        let set = try Self.state(.set)
        #expect(set.nextOnceUp == nil)
    }

    @Test("An exercise of one set has no place, since \"Set 1 of 1\" says nothing")
    func oneSet() throws {
        let state = try Self.state(
            WatchFixture.benchThenSingleArmWorkout,
            sets: 0,
            then: WatchFixture.lead,
        )
        #expect(state.line == "Barbell bench press")
        #expect(state.place == nil)
        #expect(state.bars == [[.current]])
        #expect(Self.figures(state) == ["5|reps", "45|lb"])
        #expect(state.next?.whole == "next rest 1:00")
    }

    @Test("Resting before a timed set, its time reads 1:00 with no \"min\" after it")
    func restBeforeTimedSet() throws {
        let state = try Self.state(WatchFixture.plankWorkout, sets: 1, then: 5)
        #expect(state.isResting)
        #expect(state.count?.kind == .rest)
        #expect(Self.figures(state) == ["1:00|"])
        #expect(state.next?.whole == "next 1:00")
    }

    @Test("A timed set under a minute keeps its unit, \"45\" \"seconds\"")
    func shortTimedSet() throws {
        let workout = try Workout(name: "Core", exercises: [
            WorkoutExercise(
                exercise: #require(Exercise.builtIn(id: "plank")),
                plan: ExercisePlan(sets: 2, target: .time(seconds: 45), rest: .byHand(seconds: 30)),
            ),
        ])
        let state = try Self.state(workout, sets: 1, then: 5)
        #expect(Self.figures(state) == ["45|seconds"])
    }

    @Test("After the last set: Finish workout, every bar purple, its place, and no count")
    func lastSet() throws {
        let state = try Self.state(.allLogged)
        #expect(state.line == "Finish workout")
        #expect(state.figures.isEmpty)
        #expect(state.bars == [[.done], [.done], [.done]])
        #expect(state.place == .init(word: "Set", number: 3, total: 3))
        #expect(state.side == nil)
        #expect(state.next == nil)
        #expect(state.count == nil)
        #expect(state.isFinishing)
    }

    @Test("A finished workout has no activity")
    func finished() {
        let (live, now) = WatchFixture.finished.live
        var ended = live
        ended.workoutSession = live.finishing(at: now)
        #expect(ended.activityState(at: now, locale: Self.locale) == nil)
    }

    @Test("Resting, it next changes as the rest moves on, and from then shows the set up")
    func changesAsRestMovesOn() throws {
        let (live, now) = WatchFixture.resting.live
        let change = try #require(live.activityChange(after: now))
        let rest = try #require(live.rest())
        #expect(change == live.workoutSession.date(ofClock: rest.leaveClock))
        let after = try Self.state(live, at: change)
        #expect(!after.isResting)
        #expect(after.bars == [[.done], [.current], [.toDo]])
    }

    @Test("Paused, or on a set with nothing counting, it changes only when written")
    func noChangeWithoutCount() {
        let (paused, pausedNow) = WatchFixture.longNamePausedRest.live
        #expect(paused.activityChange(after: pausedNow) == nil)
        let (set, setNow) = WatchFixture.set.live
        #expect(set.activityChange(after: setNow) == nil)
    }

    @Test("Its encoded value stays far under ActivityKit's 4 KB")
    func size() throws {
        let state = try Self.state(.longNamePausedRest)
        let data = try JSONEncoder().encode(state)
        #expect(data.count < 1024)
    }
}
