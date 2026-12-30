import Testing
@testable import WorkoutStore

/// The rules of a value that is one number for every set or one for each (`SetValues`), asked
/// through a row.
@Suite("A plan by set")
struct SetValuesTests {
    /// Goblet squat, 3 sets, Variable at 12, 10, 8 reps and 30, 35, 40 lb; Constant, 10 at 35 lb.
    static func varied() throws -> WorkoutExercise {
        try WorkoutExercise.builtIn("Goblet squat") {
            $0.repsBySet = SetValues(isVariable: true, values: [12, 10, 8])
            $0.weightBySet = SetValues(isVariable: true, values: [30, 35, 40])
        }
    }

    /// Each round's reps, or seconds.
    static func reps(_ row: WorkoutExercise) -> [Int] {
        row.rounds.map { row.plannedNumbers(round: $0).target.amount }.map { Int($0) }
    }

    static func weights(_ row: WorkoutExercise) -> [Double?] {
        row.rounds.map { row.plannedNumbers(round: $0).weight?.amount }
    }

    @Test("Going Variable starts every set at the one number; a step then changes its set alone")
    func startsAlike() throws {
        var row = try WorkoutExercise.builtIn("Goblet squat")
        row.step(.target, round: 1, by: .up)
        #expect(Self.reps(row) == [10, 10, 10], "Constant, a set has no number to step")
        row.setVariable(true, .target)
        #expect(Self.reps(row) == [10, 10, 10])
        row.step(.target, round: 1, by: .up)
        #expect(Self.reps(row) == [11, 10, 10])
        #expect(row.plan.target == .reps(10))
        #expect(!row.isVariable(.weight))
    }

    @Test("Constant brings the one number back; Variable again, the numbers that differed")
    func remembers() throws {
        var row = try Self.varied()
        row.setVariable(false, .weight)
        #expect(Self.weights(row) == [35, 35, 35])
        row.step(.weight, by: .up)
        row.setVariable(true, .weight)
        #expect(Self.weights(row) == [30, 35, 40])

        // Alike, there is nothing to bring back: they start at the one number as it is now.
        var alike = try WorkoutExercise.builtIn("Goblet squat")
        alike.setVariable(true, .weight)
        alike.setVariable(false, .weight)
        alike.setWeight(50)
        alike.setVariable(true, .weight)
        #expect(Self.weights(alike) == [50, 50, 50])
    }

    @Test("A set taken away and brought back has its number; one never held takes the last's")
    func setsComeAndGo() throws {
        var row = try Self.varied()
        row.plan.sets = 2
        #expect(Self.reps(row) == [12, 10])
        row.plan.sets = 4
        #expect(Self.reps(row) == [12, 10, 8, 8])
        row.step(.target, round: 3, by: .down)
        #expect(Self.reps(row) == [12, 10, 7, 8], "The fourth set doesn't follow the third")
    }

    @Test("A set's step and its ruler hold to the row's own steps and limits")
    func limits() throws {
        var row = try Self.varied()
        row.set(.weight, round: 2, to: 27.5)
        row.step(.weight, round: 2, by: .up)
        #expect(Self.weights(row) == [30, 30, 40])
        row.set(.weight, round: 1, to: -10)
        row.step(.weight, round: 1, by: .down)
        row.set(.weight, round: 3, to: 5000)
        #expect(Self.weights(row) == [0, 30, 1000])

        // Constant, the ruler sets the number they share.
        row.setVariable(false, .weight)
        row.set(.weight, to: 5000)
        #expect(Self.weights(row) == [1000, 1000, 1000])

        var plank = try WorkoutExercise.builtIn("Plank") { $0.target = .time(seconds: 45) }
        plank.setVariable(true, .target)
        plank.set(.target, round: 1, to: 0)
        plank.step(.target, round: 2, by: .up)
        #expect(Self.reps(plank) == [5, 50, 45])
    }

    @Test("A row as one set is planned is Constant at that set's numbers")
    func atRound() throws {
        let second = try Self.varied().at(round: 3)
        #expect(Self.reps(second) == [8, 8, 8])
        #expect(Self.weights(second) == [40, 40, 40])
    }

    @Test("An edit to one value by set lands beside another made meanwhile")
    func merges() throws {
        let base = try Self.varied()
        var (edited, meanwhile) = (base, base)
        edited.step(.weight, round: 1, by: .down)
        meanwhile.step(.target, round: 1, by: .up)
        var merged = base
        merged.plan = meanwhile.plan.merging(edited.plan, since: base.plan)
        #expect(Self.reps(merged) == [13, 10, 8])
        #expect(Self.weights(merged) == [25, 35, 40])
    }

    @Test("Joined into a superset, members keep their numbers, cut or extended by its rounds")
    func superset() throws {
        var workout = try Workout(exercises: [
            WorkoutExercise.builtIn("Push-up") { $0.sets = 4 },
            Self.varied(),
        ])
        workout.join(workout.exercises[0].id, .below)
        #expect(Self.reps(workout.exercises[1]) == [12, 10, 8, 8])
        var fewer = workout.exercises[0]
        fewer.plan.sets = 2
        workout.update(fewer)
        #expect(Self.reps(workout.exercises[1]) == [12, 10])
        workout.leaveSuperset(workout.exercises[1].id)
        workout.exercises[1].plan.sets = 3
        #expect(Self.reps(workout.exercises[1]) == [12, 10, 8])
    }

    @Test("Automatic rest is the longest any set asks for")
    func rest() throws {
        let row = try WorkoutExercise.builtIn("Barbell bench press") {
            $0.repsBySet = SetValues(isVariable: true, values: [15, 10, 5])
        }
        #expect(row.rest == 150)
        let plank = try WorkoutExercise.builtIn("Plank") {
            $0.secondsBySet = SetValues(isVariable: true, values: [20, 75, 30])
        }
        #expect(plank.rest == 75)
    }
}
