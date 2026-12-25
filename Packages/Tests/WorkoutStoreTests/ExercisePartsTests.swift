import Foundation
import Testing
@testable import WorkoutStore

/// Each built-in's parts, set by hand: how a set is measured with its default, what it holds,
/// and whether it is per side.
@Suite("Exercise parts")
struct ExercisePartsTests {
    struct Parts: Equatable, CustomStringConvertible {
        let name: String
        let sets: Int
        let target: SetTarget
        var load: Load?
        var perSide = false

        init(_ name: String, _ sets: Int, _ target: SetTarget, _ load: Load?, _ perSide: Bool) {
            self.name = name
            self.sets = sets
            self.target = target
            self.load = load
            self.perSide = perSide
        }

        var description: String {
            name
        }
    }

    @Test("Every built-in has the defaults table's parts")
    func table() {
        let actual = Exercise.builtIn.map {
            Parts(
                $0.name,
                $0.defaultPlan(in: .pounds).sets,
                $0.defaultPlan(in: .pounds).target,
                $0.load,
                $0.isPerSide,
            )
        }
        #expect(actual.count == Self.table.count)
        for (actual, expected) in zip(actual, Self.table) {
            #expect(actual == expected)
        }
    }

    @Test("The totals: 156 reps, 29 time, 6 distance; 36 per side")
    func totals() {
        let all = Exercise.builtIn
        #expect(all.count { $0.settings.measure == .reps } == 156)
        #expect(all.count { $0.settings.measure == .time } == 29)
        #expect(all.count { $0.settings.measure == .distance } == 6)
        #expect(all.count { $0.load == .single } == 19)
        #expect(all.count { $0.load == .pair } == 27)
        #expect(all.count { $0.load == .bar } == 22)
        #expect(all.count { $0.load == .stack } == 35)
        #expect(all.count { $0.load == nil } == 88)
        #expect(all.count(where: \.isPerSide) == 36)
    }

    @Test("A load goes with the kit that holds it, and starts at a weight that kit comes in")
    func loadsMatchEquipment() {
        for exercise in Exercise.builtIn {
            let (pounds, kilograms) = (
                exercise.defaultPlan(in: .pounds).weight,
                exercise.defaultPlan(in: .kilograms).weight,
            )
            #expect((pounds == nil) == (exercise.load == nil), "\(exercise.name)")
            #expect(exercise.load != nil || exercise.startsAt == nil, "\(exercise.name)")
            if exercise.load != nil, exercise.load != .bar {
                #expect(exercise.startsAt != nil, "\(exercise.name)")
            }
            if exercise.load == .bar, let pounds, let kilograms {
                // The bar, and a pair of plates or none: 5 lb or 2.5 kg each at the lightest.
                let empty: (pounds: Double, kilograms: Double) =
                    exercise.equipment.contains(.ezBar) ? (25, 10) : (45, 20)
                let (pounds, kilograms) = (
                    pounds.amount - empty.pounds, kilograms.amount - empty.kilograms,
                )
                #expect(pounds >= 0 && kilograms >= 0, "\(exercise.name)")
                #expect(pounds.truncatingRemainder(dividingBy: 10) == 0, "\(exercise.name)")
                #expect(kilograms.truncatingRemainder(dividingBy: 5) == 0, "\(exercise.name)")
            }
            if let pounds, let kilograms, exercise.load != .bar {
                #expect(pounds.amount.truncatingRemainder(dividingBy: 5) == 0, "\(exercise.name)")
                // Dumbbells come in 2 kg steps, kettlebells in 4; a medicine ball starts at 4, and
                // a stack goes by 2.5.
                let kilogramStep: Double = exercise.load == .stack
                    ? 2.5 : exercise.equipment.contains(.kettlebell) ? 4 : 2
                #expect(
                    kilograms.amount.truncatingRemainder(dividingBy: kilogramStep) == 0,
                    "\(exercise.name)",
                )
            }
            let bars: Set<Equipment> = [.barbell, .ezBar, .trapBar]
            let hasBar = !exercise.equipment.isDisjoint(with: bars)
            #expect((exercise.load == .bar) == hasBar, "\(exercise.name)")
            let held: Set<Equipment> = [.dumbbells, .kettlebell, .medicineBall]
            #expect(
                (exercise.load == .single || exercise.load == .pair)
                    == !exercise.equipment.isDisjoint(with: held),
                "\(exercise.name)",
            )
        }
    }

    @Test("A bar starts empty, unless it is pulled from the floor", arguments: [
        ("Barbell back squat", 45.0, 20.0), ("Barbell bench press", 45, 20),
        ("Barbell overhead press", 45, 20), ("Barbell deadlift", 95, 40), ("Barbell row", 65, 30),
    ])
    func barStarts(name: String, pounds: Double, kilograms: Double) throws {
        let exercise = try Exercise.builtIn(named: name)
        #expect(exercise.defaultPlan(in: .pounds).weight == Weight(pounds, .pounds))
        #expect(exercise.defaultPlan(in: .kilograms).weight == Weight(kilograms, .kilograms))
    }

    @Test("Waiter carry and Medicine ball toss start at 10 lb", arguments: [
        "Waiter carry", "Medicine ball toss",
    ])
    func startsAtTenPounds(name: String) throws {
        let exercise = try Exercise.builtIn(named: name)
        #expect(exercise.defaultPlan(in: .pounds).weight == Weight(10, .pounds))
    }

    @Test("A new row starts with its exercise's default plan, and has only its exercise's parts")
    func newRowAndParts() throws {
        let bench = try Exercise.builtIn(named: "Barbell bench press")
        #expect(WorkoutExercise(exercise: bench, weightUnit: .pounds).plan == bench
            .defaultPlan(in: .pounds))
        #expect(bench.planParts == [.sets, .target, .weight])
        #expect(try Exercise.builtIn(named: "Pigeon stretch").planParts == [.sets, .target])
    }

    @Test("A new weight takes the region's unit: lb in the US, kg elsewhere")
    func regionUnit() {
        #expect(WeightUnit(region: Locale(identifier: "en_US")) == .pounds)
        #expect(WeightUnit(region: Locale(identifier: "en_GB")) == .kilograms)
        #expect(WeightUnit(region: Locale(identifier: "de_DE")) == .kilograms)
    }
}
