import Foundation
import Testing
@testable import WorkoutRules

/// Where an exercise added to a workout starts, from what it was last set at and the row it was
/// last logged on. Which of the two an add finds is `AppSessionLastNumbersTests`'.
@Suite("A new row's starting plan")
struct StartingPlanTests {
    private typealias Fixture = LogFixture

    private static let earlier = Fixture.now.addingTimeInterval(-60)
    private static let later = Fixture.now.addingTimeInterval(60)

    /// The Bulgarian split squat, a pair of dumbbells done a side at a time: 3 × 10 at 20 lb.
    private let squat: Exercise
    /// A row of it at 4 × 8, 30 lb.
    private let row: WorkoutExercise

    init() throws {
        squat = try Exercise.builtIn(named: "Bulgarian split squat")
        row = WorkoutExercise(
            exercise: squat,
            plan: ExercisePlan(sets: 4, target: .reps(8), weight: Weight(30, .pounds)),
        )
    }

    /// `row` as logged, a round for each of `reps`, at `weight`.
    private func logged(_ reps: [Int], at weight: Double = 30, side: Side? = nil) throws
        -> LoggedRow
    {
        let sets = reps.enumerated().map { index, reps in
            Fixture.set(
                squat.id,
                round: index + 1,
                .reps(reps),
                Weight(weight, .pounds),
                side: side,
                row: row.id,
            )
        }
        return try #require(Fixture.workoutSession(daysAgo: 0, sets).lastLogged(squat.id))
    }

    private func start(
        lastSet: LastNumbers? = nil,
        lastLogged: LoggedRow? = nil,
        on row: WorkoutExercise? = nil,
    ) -> ExercisePlan {
        squat.startingPlan(in: .pounds, lastSet: lastSet, lastLogged: lastLogged, on: row)
    }

    @Test("Never used, it starts at its defaults")
    func neverUsed() {
        #expect(start() == squat.defaultPlan(in: .pounds))
    }

    @Test("The later of last set and last logged counts")
    func laterCounts() throws {
        let logged = try logged([8, 8, 8, 6], at: 35)
        let before = LastNumbers(row.plan, setAt: Self.earlier)
        let after = LastNumbers(row.plan, setAt: Self.later)
        #expect(start(lastSet: after, lastLogged: logged, on: row) == row.plan)
        #expect(start(lastSet: before, lastLogged: logged, on: row)
            == ExercisePlan(sets: 4, target: .reps(6), weight: Weight(35, .pounds)))
    }

    @Test("A workout ended early keeps its row's sets; with the row gone, the rounds logged count")
    func setsOfALog() throws {
        let logged = try logged([8, 8])
        #expect(start(lastLogged: logged, on: row).sets == 4)
        #expect(start(lastLogged: logged).sets == 2)
    }

    @Test("A round done a side at a time counts as its lesser side")
    func perSide() {
        let sides = [(Side.left, 9), (.right, 7)].map { side, reps in
            Fixture.set(
                squat.id,
                .reps(reps),
                Weight(30, .pounds),
                side: side,
                row: row.id,
            )
        }
        let logged = Fixture.workoutSession(daysAgo: 0, sides).lastLogged(squat.id)
        #expect(start(lastLogged: logged, on: row).target == .reps(7))
    }

    @Test("Set at different numbers a set, it starts so, each round logged at its own")
    func variable() throws {
        var varied = row
        varied.plan.repsBySet = SetValues(isVariable: true, values: [12, 10, 8, 6, 5])
        let set = start(lastSet: LastNumbers(varied.plan, setAt: Self.earlier))
        // The fifth, kept past the row's four sets, stays behind.
        #expect(set.repsBySet == SetValues(isVariable: true, values: [12, 10, 8, 6]))
        let done = try start(lastLogged: logged([12, 9], at: 35), on: varied)
        #expect(done.repsBySet == SetValues(isVariable: true, values: [12, 9, 8, 6]))
        #expect(done.weight == Weight(35, .pounds))
    }

    @Test("Swapped partway, each exercise starts from its own rounds alone")
    func swappedPartway() {
        let sets = [(squat.id, 1, 12), (squat.id, 2, 10), ("lunge", 3, 5)].map { id, round, reps in
            Fixture.set(id, round: round, .reps(reps), Weight(30, .pounds), row: row.id)
        }
        let done = Fixture.workoutSession(daysAgo: 0, sets)
        #expect(done.lastLogged(squat.id)?.rounds.map(\.round) == [1, 2])
        #expect(done.lastLogged("lunge")?.rounds.map(\.round) == [3])
        // At different numbers a set, where each round logged counts.
        var varied = row
        varied.plan.repsBySet = SetValues(isVariable: true, values: [8, 8, 8, 8])
        #expect(start(lastLogged: done.lastLogged(squat.id), on: varied).repsBySet.values
            == [12, 10, 8, 8])
    }

    @Test("Numbers kept while Constant, and a rest set by hand, stay with their row")
    func leavesTheRest() {
        var plan = row.plan
        plan.repsBySet.values = [12, 10, 8]
        plan.rest = .byHand(seconds: 120)
        #expect(start(lastSet: LastNumbers(plan, setAt: Self.earlier)) == row.plan)
    }

    @Test("Turned from reps to time and back, it finds each measure's last number")
    func measureChanged() {
        var settings = squat.settings
        settings.measure = .time
        let timed = Exercise(
            builtIn: squat,
            customized: Customization(of: squat, to: settings),
        )
        let reps = LastNumbers(row.plan, setAt: Self.earlier)
        // Never timed: the default time, at the last sets and weight.
        var plan = timed.startingPlan(in: .pounds, lastSet: reps, lastLogged: nil, on: nil)
        #expect(plan.target == timed.defaultPlan(in: .pounds).target)
        #expect(plan.sets == 4)
        #expect(plan.weight == Weight(30, .pounds))
        plan.target = .time(seconds: 50)
        let both = LastNumbers(plan, setAt: Self.later, keeping: reps)
        #expect(timed.startingPlan(in: .pounds, lastSet: both, lastLogged: nil, on: nil) == plan)
        #expect(start(lastSet: both).target == .reps(8))
    }

    @Test("Logged in reps before it was timed, only its weight carries")
    func loggedInAnotherMeasure() throws {
        var settings = squat.settings
        settings.measure = .time
        let timed = Exercise(
            builtIn: squat,
            customized: Customization(of: squat, to: settings),
        )
        let plan = try timed.startingPlan(
            in: .pounds,
            lastSet: nil,
            lastLogged: logged([8, 8, 8], at: 45),
            on: nil,
        )
        #expect(plan.target == timed.defaultPlan(in: .pounds).target)
        #expect(plan.weight == Weight(45, .pounds))
    }

    @Test("A timed set logged at no time leaves the row's time")
    func loggedAtZero() throws {
        let plank = try WorkoutExercise.builtIn("Plank")
        let set = Fixture.set("plank", .time(seconds: 0), row: plank.id)
        let plan = plank.exercise.startingPlan(
            in: .pounds,
            lastSet: nil,
            lastLogged: Fixture.workoutSession(daysAgo: 0, [set]).lastLogged("plank"),
            on: plank,
        )
        #expect(plan == plank.plan)
    }

    @Test("Joining rows, or an edit to a rest, sets no row's numbers; stepping rounds sets each's")
    func rowsAnEditSet() throws {
        let bench = try WorkoutExercise.builtIn("Barbell bench press")
        let workout = Workout(exercises: [row, bench])
        var joined = workout
        joined.join(row.id, .below)
        #expect(joined.exercises.map(\.plan.sets) == [4, 4])
        #expect(workout.rowsSet(in: joined).isEmpty)
        // A row joining gives its count to the superset it joins, whose id stays.
        var three = joined
        try three.exercises.append(WorkoutExercise.builtIn("Push-up"))
        var joinedAgain = three
        joinedAgain.join(three.exercises[2].id, .above)
        #expect(joinedAgain.exercises.map(\.plan.sets) == [3, 3, 3])
        #expect(three.rowsSet(in: joinedAgain).isEmpty)
        var rested = workout
        rested.exercises[0].setRest(90)
        #expect(workout.rowsSet(in: rested).isEmpty)
        var stepped = joined.exercises[0]
        stepped.step(.sets, by: .up)
        var rounds = joined
        rounds.update(stepped)
        #expect(joined.rowsSet(in: rounds).map(\.id) == [row.id, bench.id])
    }
}
