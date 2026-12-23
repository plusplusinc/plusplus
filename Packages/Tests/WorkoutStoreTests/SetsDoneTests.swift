import Foundation
import Testing
@testable import WorkoutStore

/// "Sets done": what is done plus what is left, a left and right pair one set, the same on the
/// phone, the Watch, and in Log.
@Suite("Sets done")
struct SetsDoneTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1000)
    private static let locale = Locale(identifier: "en_US")

    private static func live(_ rows: [WorkoutExercise]) -> LiveWorkout {
        let workout = Workout(exercises: rows)
        return LiveWorkout(
            workout: workout,
            workoutSession: WorkoutSession(
                workoutID: workout.id,
                workoutName: "Upper",
                startedAt: start,
            ),
        )
    }

    /// `live` with its next `count` sets logged, in the workout's order.
    private static func logging(_ count: Int, on live: LiveWorkout) throws -> LiveWorkout {
        var logged = live
        for _ in 0 ..< count {
            let set = try #require(logged.currentSet)
            let row = try #require(logged.workout.exercises.first { $0.id == set.row })
            logged.workoutSession = logged.workoutSession.logging(set, of: row, at: start)
        }
        return logged
    }

    /// The phone's words, the Watch's time page, and, once every set is logged, the Watch's
    /// finish page: each the same "done of total".
    private static func counts(_ live: LiveWorkout) -> [String] {
        let now = start + 60
        var counts = [
            live.setsText(locale: locale),
            live.watchTimePage(at: now, locale: locale).count,
        ]
        if let face = live.watchFace(at: now, locale: locale),
           case let .allLogged(count, _) = face.middle
        {
            counts.append(count + " sets")
        }
        return counts
    }

    @Test("Removing a finished exercise counts what is done plus what is left: 3 of 9, then 9 of 9")
    func removedFinished() throws {
        let rows = try ["Push-up", "Pull-up", "Goblet squat"].map { name in
            try WorkoutExercise.builtIn(name) { $0.sets = 3 }
        }
        var live = try Self.logging(3, on: Self.live(rows))
        live.workout.remove(rows[0].id)
        #expect(Self.counts(live) == ["3 of 9 sets", "3 of 9 sets"])
        #expect(live.watchTimePage(at: Self.start, locale: Self.locale).doneShare == 3.0 / 9)
        live = try Self.logging(6, on: live)
        #expect(live.isDone)
        #expect(Self.counts(live) == ["9 of 9 sets", "9 of 9 sets", "9 of 9 sets"])
        #expect(LinkEnd(live.workoutSession, at: Self.start + 60).sets == 9)
    }

    @Test("Sets lowered under what is logged keep their credit and never pass the total")
    func lowered() throws {
        let rows = try ["Push-up", "Pull-up"].map { name in
            try WorkoutExercise.builtIn(name) { $0.sets = 3 }
        }
        var live = try Self.logging(3, on: Self.live(rows))
        live.workout.exercises[0].plan.sets = 2
        #expect(Self.counts(live) == ["3 of 6 sets", "3 of 6 sets"])
    }

    @Test("A left and right pair is one set on the phone, the Watch, and in Log")
    func pairIsOneSet() throws {
        let row = try WorkoutExercise.builtIn("Dumbbell row") { $0.sets = 2 }
        var live = try Self.logging(2, on: Self.live([row]))
        #expect(Self.counts(live) == ["1 of 2 sets", "1 of 2 sets"])
        live = try Self.logging(1, on: live)
        #expect(Self.counts(live) == ["1 of 2 sets", "1 of 2 sets"], "One side is not a set")
        live = try Self.logging(1, on: live)
        #expect(Self.counts(live) == ["2 of 2 sets", "2 of 2 sets", "2 of 2 sets"])
        #expect(live.workoutSession.setsDone == 2)
        #expect(live.workoutSession.loggedExercises(in: .builtIn).flatMap(\.rounds).count == 2)
        #expect(LinkEnd(live.workoutSession, at: Self.start + 60).sets == 2)
    }

    @Test("Half a set is not a set: removed, or finished on, it counts nowhere")
    func halfSet() throws {
        let row = try WorkoutExercise.builtIn("Dumbbell row") { $0.sets = 2 }
        let push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 3 }
        var live = try Self.logging(1, on: Self.live([row, push]))
        #expect(Self.counts(live) == ["0 of 5 sets", "0 of 5 sets"])
        live.workout.remove(row.id)
        #expect(Self.counts(live) == ["0 of 3 sets", "0 of 3 sets"])
        var ended = try Self.logging(3, on: Self.live([row]))
        #expect(Self.counts(ended) == ["1 of 2 sets", "1 of 2 sets"])
        ended.workoutSession = ended.workoutSession.finishing(at: Self.start + 60)
        #expect(ended.workoutSession.setsDone == 1)
        #expect(LinkEnd(ended.workoutSession, at: Self.start + 60).sets == 1)
    }

    @Test("A walking lunge's left and right are one set; one logged per side before still reads")
    func walkingLunge() throws {
        let lunge = try WorkoutExercise.builtIn("Walking lunge") { $0.sets = 2 }
        #expect(!lunge.exercise.isPerSide, "Its sides alternate within a set")
        var live = Self.live([lunge])
        #expect(live.logText == "Log set")
        // Logged left and right, as before this change, then carried on with no side.
        for side in Side.allCases {
            live.workoutSession = live.workoutSession.logging(
                PlannedSet(row: lunge.id, round: 1, side: side),
                of: lunge,
                at: Self.start,
            )
        }
        #expect(live.currentSet == PlannedSet(row: lunge.id, round: 2, side: nil))
        #expect(Self.counts(live) == ["1 of 2 sets", "1 of 2 sets"])
        let logged = try #require(live.workoutSession.loggedExercises(in: .builtIn).first)
        #expect(logged.rounds.count == 1)
        #expect(logged.isPerSide, "Log says how it was done")
        #expect(live.workoutSession.setsDone == 1)
    }
}
