import Foundation
import Testing
@testable import WorkoutStore

/// A weight in one unit read, stepped, and logged in the other: what is stored stays as it was
/// until the weight itself is edited.
@Suite("A weight shown in the other unit")
struct WeightShownTests {
    private static let locale = Locale(identifier: "en_US")

    /// A row of `name` as with `unit` the app's, planned at `weight` in whatever unit that is.
    private static func row(
        _ name: String,
        at weight: Weight,
        in unit: WeightUnit,
    ) throws -> WorkoutExercise {
        let exercise = try Exercise.builtIn(named: name).weighed(in: unit)
        var row = WorkoutExercise(exercise: exercise, weightUnit: unit)
        row.plan.weight = weight
        return row
    }

    @Test("Converted there and back, every weight is the amount it was")
    func thereAndBack() {
        for step in 0 ... 400 {
            let pounds = Weight(Double(step) * 2.5, .pounds)
            #expect(pounds.shown(in: .kilograms).shown(in: .pounds) == pounds)
            let kilograms = Weight(Double(step) * 1.25, .kilograms)
            #expect(kilograms.shown(in: .pounds).shown(in: .kilograms) == kilograms)
        }
        #expect(Weight(45, .pounds).shown(in: .pounds) == Weight(45, .pounds))
        #expect(Weight(45, .pounds).shown(in: nil) == Weight(45, .pounds))
    }

    @Test("A converted weight reads to one decimal, and one someone set reads as set")
    func text() {
        let bar = Weight(135, .pounds).shown(in: .kilograms)
        #expect(bar.text(locale: Self.locale) == "61.2\u{a0}kg")
        #expect(bar.text(locale: Self.locale, decimals: 1 ... 2) == "61.2\u{a0}kg")
        #expect(bar.spokenText(locale: Self.locale) == "61.2 kilograms")
        #expect(Weight(16, .kilograms).shown(in: .pounds).text(locale: Self.locale)
            == "35.3\u{a0}lb")
        #expect(Weight(1.25, .kilograms).text(locale: Self.locale) == "1.25\u{a0}kg")
    }

    @Test("A row reads in its exercise's unit, and reading it changes nothing stored")
    func rowReads() throws {
        let row = try Self.row("Barbell bench press", at: Weight(135, .pounds), in: .kilograms)
        #expect(row.value(of: .weight, locale: Self.locale) == "61.2\u{a0}kg")
        #expect(row.plannedNumbers(round: 1).weight?.unit == .kilograms)
        #expect(row.plan.weight == Weight(135, .pounds))
    }

    @Test("A step goes to the next mark of the unit shown, and is stored in it")
    func steps() throws {
        let bar = try Self.row("Barbell bench press", at: Weight(45, .pounds), in: .kilograms)
        var up = bar
        up.step(.weight, by: .up)
        #expect(up.plan.weight == Weight(22.5, .kilograms))
        var down = bar
        down.step(.weight, by: .down)
        #expect(down.plan.weight == Weight(20, .kilograms))
        var bell = try Self.row("Goblet squat", at: Weight(16, .kilograms), in: .pounds)
        bell.step(.weight, by: .up)
        #expect(bell.plan.weight == Weight(40, .pounds))
    }

    @Test("Stepping the reps leaves the weight in the unit it was stored in")
    func otherParts() throws {
        var row = try Self.row("Barbell bench press", at: Weight(135, .pounds), in: .kilograms)
        row.step(.target, by: .up)
        #expect(row.plan.weight == Weight(135, .pounds))
    }

    @Test("Weights by set read in the unit shown, and one changed takes the others with it")
    func bySet() throws {
        var row = try Self.row("Barbell bench press", at: Weight(100, .pounds), in: .kilograms)
        row.plan.sets = 3
        row.plan.weightBySet = SetValues(isVariable: true, values: [100, 110, 120])
        let read = (1 ... 3).map { row.plannedNumbers(round: $0).weight }
        #expect(read == [100, 110, 120].map { Weight($0, .pounds).shown(in: .kilograms) })

        row.set(.weight, round: 2, to: 52.5)
        #expect(row.plan.weight?.unit == .kilograms)
        #expect(row.plannedNumbers(round: 2).weight == Weight(52.5, .kilograms))
        let first = try #require(row.plannedNumbers(round: 1).weight)
        #expect(first.shown(in: .pounds) == Weight(100, .pounds))
    }

    @Test("Turned Variable, a converted weight fills its sets in the unit shown")
    func turnedVariable() throws {
        var row = try Self.row("Barbell bench press", at: Weight(100, .pounds), in: .kilograms)
        row.setVariable(true, .weight)
        #expect(row.plannedNumbers(round: 2).weight?.shown(in: .pounds) == Weight(100, .pounds))
    }

    @Test("A new row starts at the empty bar and the bells of its exercise's unit")
    func starts() throws {
        let bar = try Exercise.builtIn(named: "Barbell bench press").weighed(in: .kilograms)
        #expect(WorkoutExercise(exercise: bar, weightUnit: .pounds).plan.weight
            == Weight(20, .kilograms))
        let bell = try Exercise.builtIn(named: "Goblet squat")
        #expect(WorkoutExercise(exercise: bell, weightUnit: .pounds).plan.weight?.unit == .pounds)
    }

    @Test("A set logged in pounds reads in kilograms, and a change of its reps keeps the pounds")
    func logged() throws {
        let pounds = try Workout(exercises: [
            WorkoutExercise.builtIn("Barbell bench press") { $0.weight = Weight(135, .pounds) },
        ])
        let live = SetNumbersTests.live(pounds)
        let set = try #require(live.currentSet)
        let logged = try #require(live.handling(.did(.log(set)), at: SetNumbersTests.at(5)))
        var turned = logged.workout
        let row = turned.exercises[0]
        turned.exercises[0] = WorkoutExercise(
            id: row.id,
            exercise: row.exercise.weighed(in: .kilograms),
            plan: row.plan,
        )
        let shown = try #require(logged.handling(.edited(turned), at: SetNumbersTests.at(6)))
        let read = try #require(shown.numbers(of: set))
        #expect(read.weight?.text(locale: Self.locale) == "61.2\u{a0}kg")
        #expect(shown.workoutSession.sets.first?.numbers.weight == Weight(135, .pounds))

        let fewer = SetNumbers(target: .reps(6), weight: read.weight)
        let changed = shown.workoutSession.changing(set, to: fewer).sets.first?.numbers
        #expect(changed == SetNumbers(target: .reps(6), weight: Weight(135, .pounds)))
        let heavier = SetNumbers(target: .reps(6), weight: Weight(65, .kilograms))
        #expect(shown.workoutSession.changing(set, to: heavier).sets.first?.numbers == heavier)
    }

    @Test("Log reads both units in the exercise's, or the app's once it is deleted")
    func log() {
        let bench = "barbell-bench-press"
        let session = LogFixture.workoutSession(daysAgo: 0, [
            LogFixture.set(bench, round: 1, .reps(8), Weight(135, .pounds)),
            LogFixture.set(bench, round: 2, .reps(8), Weight(60, .kilograms)),
            LogFixture.set("gone", .reps(8), Weight(45, .pounds)),
        ])
        let list = ExerciseList(created: [], equipment: EquipmentList(appWeightUnit: .kilograms))
        let exercises = session.loggedExercises(in: list)
        let units = exercises.flatMap(\.rounds).flatMap(\.sides).map(\.numbers.weight?.unit)
        #expect(units == [.kilograms, .kilograms, .kilograms])
        #expect(exercises[0].topSet.numbers.weight?.text(locale: Self.locale) == "61.2\u{a0}kg")
        #expect(session.loggedExercises(in: .builtIn)[0].topSet.numbers.weight
            == Weight(135, .pounds))
    }

    @Test("A gain between converted weights reads to one decimal")
    func gain() {
        func top(_ weight: Weight) -> TopSet {
            TopSet(SetNumbers(target: .reps(5), weight: weight.shown(in: .kilograms)))
        }
        let gained = top(Weight(140, .pounds)).change(from: top(Weight(135, .pounds)))
        #expect(gained == .up(.weight(Weight(2.3, .kilograms))))
        #expect(top(Weight(135, .pounds)).change(from: top(Weight(135, .pounds))) == .same)
    }

    @Test("Two weights that read alike are no gain, so the reps decide")
    func readsAlike() {
        let kilograms = Weight(10, .kilograms).shown(in: .pounds)
        let earlier = TopSet(SetNumbers(target: .reps(8), weight: kilograms))
        let later = TopSet(SetNumbers(target: .reps(12), weight: Weight(22, .pounds)))
        #expect(later.change(from: earlier) == .up(.reps(4, withWeight: true)))
    }

    @Test("A weight past the most pounds a plan holds is edited from that most, never lost")
    func pastTheLimit() throws {
        let row = try Self.row("Barbell bench press", at: Weight(500, .kilograms), in: .pounds)
        var edited = row
        edited.setVariable(true, .weight)
        #expect(edited.plan.weight == Weight(1000, .pounds))
        let session = LogFixture.workoutSession(daysAgo: 0, [LogFixture.set(
            row.exercise.id,
            .reps(8),
            Weight(500, .kilograms).shown(in: .pounds),
            row: row.id,
        )])
        let start = row.exercise.startingPlan(
            in: .pounds,
            lastSet: nil,
            lastLogged: session.lastLogged(row.exercise.id),
            on: row,
        )
        #expect(start.weight == Weight(500, .kilograms))
    }

    @Test("Weights by set last logged in the other unit are taken at the same mass")
    func lastLogged() throws {
        let squat = try Exercise.builtIn(named: "Goblet squat")
        var plan = ExercisePlan(sets: 2, target: .reps(8), weight: Weight(40, .pounds))
        plan.weightBySet = SetValues(isVariable: true, values: [40, 45])
        let row = WorkoutExercise(exercise: squat, plan: plan)
        let session = LogFixture.workoutSession(daysAgo: 0, [
            LogFixture.set(squat.id, round: 1, .reps(8), Weight(20, .kilograms), row: row.id),
            LogFixture.set(squat.id, round: 2, .reps(8), Weight(24, .kilograms), row: row.id),
        ])
        let start = squat.startingPlan(
            in: .pounds,
            lastSet: nil,
            lastLogged: session.lastLogged(squat.id),
            on: row,
        )
        let kilograms = start.weightBySet.values.map { Weight($0, .pounds).shown(in: .kilograms) }
        #expect(kilograms == [Weight(20, .kilograms), Weight(24, .kilograms)])
    }

    @Test("Every kind of load crosses to the Watch", arguments: [
        Load.single, .pair, .bar, .stack,
    ])
    func loadCrosses(load: Load) {
        #expect(Load(wire: "\(load)") == load)
    }

    @Test("The Watch is sent each weight in the unit shown, and shows the row in it")
    func wire() throws {
        let row = try Self.row("Barbell bench press", at: Weight(135, .pounds), in: .kilograms)
        let sent = WirePlan(Workout(exercises: [row]))
        let read = try JSONDecoder().decode(WirePlan.self, from: JSONEncoder().encode(sent))
        let watch = try #require(read.workout.exercises.first)
        #expect(watch.exercise.weightUnit == .kilograms)
        #expect(watch.plannedNumbers(round: 1) == row.plannedNumbers(round: 1))
    }
}
