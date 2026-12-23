import Foundation
import Testing
@testable import WorkoutStore

/// The rest after a superset's member when a reorder mid-round brings it up twice in a row.
@Suite("Superset rest after a reorder")
struct SupersetReorderRestTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1000)

    /// Barbell row and push-up in a superset of 3 rounds resting 30 s, the row's first set
    /// logged, then push-up moved above the row: push-up 1 is up, and push-up 2 follows it,
    /// opening round 2.
    private static func reordered() throws -> (live: LiveWorkout, push: WorkoutExercise.ID) {
        var workout = try Workout(exercises: [
            WorkoutExercise.builtIn("Barbell row") { $0.sets = 3 },
            WorkoutExercise.builtIn("Push-up") { $0.sets = 3 },
        ])
        let (row, push) = (workout.exercises[0].id, workout.exercises[1].id)
        workout.join(row, .below)
        workout.setRestAfterRound(30, of: row)
        let first = try #require(workout.setOrder.first)
        let session = WorkoutSession(workoutID: workout.id, workoutName: "Test", startedAt: start)
            .logging(first, of: workout.exercises[0], at: start.addingTimeInterval(10))
        var live = LiveWorkout(workout: workout, workoutSession: session)
        live.workout.move(push, to: .before(row, joining: .below))
        return (live, push)
    }

    @Test("Reordered mid-round so one member comes up twice, its round's rest runs between them")
    func restBetweenTheTwo() throws {
        var (live, push) = try Self.reordered()
        let first = try #require(live.currentSet)
        #expect(first.row == push && first.round == 1)
        let step = live.step(logging: first)
        #expect(live.restLength(after: first, leadingTo: step) == 30)
        live.workoutSession = try live.workoutSession.logging(
            first,
            of: #require(live.currentExercise),
            at: Self.start.addingTimeInterval(20),
        )
        #expect(live.currentSet == PlannedSet(row: push, round: 2, side: nil))
        #expect(live.rest()?.length == 30)
        #expect(live.rests(after: first, leadingTo: step))
    }

    @Test("""
    A member done per side, reordered to come up twice, rests the round's rest after its right \
    side, none between its sides, and keeps it when Per side is turned off mid-rest
    """)
    func perSideMember() throws {
        var workout = try Workout(exercises: [
            WorkoutExercise.builtIn("Barbell row") { $0.sets = 3 },
            WorkoutExercise.builtIn("Bulgarian split squat") { $0.sets = 3 },
        ])
        let (row, squat) = (workout.exercises[0].id, workout.exercises[1].id)
        workout.join(row, .below)
        workout.setRestAfterRound(30, of: row)
        let first = try #require(workout.setOrder.first)
        var live = LiveWorkout(
            workout: workout,
            workoutSession: WorkoutSession(
                workoutID: workout.id,
                workoutName: "Test",
                startedAt: Self.start,
            ).logging(first, of: workout.exercises[0], at: Self.start.addingTimeInterval(10)),
        )
        live.workout.move(squat, to: .before(row, joining: .below))
        for (side, rest) in [(Side.left, 0), (.right, 30)] {
            let set = try #require(live.currentSet)
            #expect(set == PlannedSet(row: squat, round: 1, side: side))
            #expect(live.restLength(after: set, leadingTo: live.step(logging: set)) == rest)
            live.workoutSession = try live.workoutSession.logging(
                set,
                of: #require(live.currentExercise),
                at: Self.start.addingTimeInterval(20),
            )
        }
        #expect(live.currentSet == PlannedSet(row: squat, round: 2, side: .left))
        #expect(live.rest()?.length == 30)

        // Per side off mid-rest: set 1 stays done by its two sides, and the rest runs on.
        let member = live.workout.exercises[0]
        var settings = member.exercise.settings
        settings.isPerSide = false
        live.workout.exercises[0] = WorkoutExercise(
            id: member.id,
            exercise: Exercise(
                builtIn: member.exercise,
                customized: Customization(of: member.exercise, to: settings),
            ),
            plan: member.plan,
            supersetID: member.supersetID,
            roundRest: member.roundRest,
        )
        #expect(live.currentSet == PlannedSet(row: squat, round: 2, side: nil))
        #expect(live.rest()?.length == 30)
    }
}
