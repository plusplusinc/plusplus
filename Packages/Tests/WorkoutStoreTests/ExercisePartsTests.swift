import Foundation
import Testing
@testable import WorkoutStore

/// Each built-in's parts, set by hand: how a set is measured with its default, what it holds,
/// and whether it is per side.
@Suite("Exercise parts")
struct ExercisePartsTests {
    private struct Parts: Equatable, CustomStringConvertible {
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

    private static let table: [Parts] = [
        Parts("Backward arm circles", 1, .time(seconds: 30), nil, false),
        Parts("Balance board hold", 3, .time(seconds: 30), nil, false),
        Parts("Band external rotation", 2, .reps(15), nil, true),
        Parts("Band internal rotation", 2, .reps(15), nil, true),
        Parts("Band lat pulldown", 3, .reps(12), nil, false),
        Parts("Band pull-apart", 3, .reps(15), nil, false),
        Parts("Band row", 3, .reps(12), nil, false),
        Parts("Band shoulder dislocate", 1, .reps(10), nil, false),
        Parts("Band-assisted pull-up", 3, .reps(6), nil, false),
        Parts("Barbell back squat", 3, .reps(5), .bar, false),
        Parts("Barbell bench press", 3, .reps(5), .bar, false),
        Parts("Barbell deadlift", 3, .reps(5), .bar, false),
        Parts("Barbell overhead press", 3, .reps(5), .bar, false),
        Parts("Barbell row", 3, .reps(8), .bar, false),
        Parts("Biceps curl", 3, .reps(12), .pair, false),
        Parts("Bodyweight squat", 2, .reps(15), nil, false),
        Parts("Bulgarian split squat", 3, .reps(10), .pair, true),
        Parts("Burpee", 3, .reps(10), nil, false),
        Parts("Calf raise", 3, .reps(15), .pair, false),
        Parts("Calf stretch", 1, .time(seconds: 30), nil, true),
        Parts("Cat-cow", 1, .reps(10), nil, false),
        Parts("Child\u{2019}s pose", 1, .time(seconds: 60), nil, false),
        Parts("Chin-up", 3, .reps(3), nil, false),
        Parts("Cross-body shoulder stretch", 1, .time(seconds: 30), nil, true),
        Parts("Crunch", 3, .reps(12), nil, false),
        Parts("Cycling", 1, .distance(Distance(5, .miles)), nil, false),
        Parts("Dead bug", 3, .reps(10), nil, false),
        Parts("Dead hang", 3, .time(seconds: 30), nil, false),
        Parts("Decline push-up", 3, .reps(10), nil, false),
        Parts("Doorway chest stretch", 1, .time(seconds: 60), nil, false),
        Parts("Dumbbell bench press", 3, .reps(10), .pair, false),
        Parts("Dumbbell fly", 3, .reps(12), .pair, false),
        Parts("Dumbbell goblet squat", 3, .reps(10), .single, false),
        Parts("Dumbbell row", 3, .reps(10), .single, true),
        Parts("Face pull", 3, .reps(15), nil, false),
        Parts("Farmer\u{2019}s carry", 3, .time(seconds: 30), .pair, false),
        Parts("Forward arm circles", 1, .time(seconds: 30), nil, false),
        Parts("Glute bridge", 3, .reps(12), nil, false),
        Parts("Goblet squat", 3, .reps(10), .single, false),
        Parts("Hammer curl", 3, .reps(12), .pair, false),
        Parts("Hamstring stretch", 1, .time(seconds: 60), nil, true),
        Parts("Hanging knee raise", 3, .reps(10), nil, false),
        Parts("Hip thrust", 3, .reps(10), .bar, false),
        Parts("Inchworm", 1, .reps(8), nil, false),
        Parts("Incline dumbbell press", 3, .reps(10), .pair, false),
        Parts("Incline push-up", 3, .reps(10), nil, false),
        Parts("Incline reverse fly", 3, .reps(12), .pair, false),
        Parts("Inverted row", 3, .reps(10), nil, false),
        Parts("Jump rope", 3, .time(seconds: 60), nil, false),
        Parts("Jumping jacks", 1, .time(seconds: 60), nil, false),
        Parts("Kettlebell swing", 3, .reps(15), .single, false),
        Parts("Kneeling hip flexor stretch", 1, .time(seconds: 60), nil, true),
        Parts("Lateral raise", 3, .reps(12), .pair, false),
        Parts("Lying leg raise", 3, .reps(10), nil, false),
        Parts("Medicine ball toss", 3, .reps(10), .single, false),
        Parts("Mountain climber", 3, .time(seconds: 30), nil, false),
        Parts("Overhead press", 3, .reps(10), .pair, false),
        Parts("Pallof press", 3, .reps(10), nil, true),
        Parts("Pigeon stretch", 1, .time(seconds: 60), nil, true),
        Parts("Plank", 3, .time(seconds: 30), nil, false),
        Parts("Pull-up", 3, .reps(3), nil, false),
        Parts("Push-up", 3, .reps(10), nil, false),
        Parts("Reverse lunge", 3, .reps(10), .pair, true),
        Parts("Ring dip", 3, .reps(3), nil, false),
        Parts("Ring push-up", 3, .reps(10), nil, false),
        Parts("Romanian deadlift", 3, .reps(10), .pair, false),
        Parts("Rowing", 1, .distance(Distance(500, .meters)), nil, false),
        Parts("Running", 1, .distance(Distance(1, .miles)), nil, false),
        Parts("Side plank", 3, .time(seconds: 30), nil, true),
        Parts("Skull crusher", 3, .reps(12), .pair, false),
        Parts("Stationary bike ride", 1, .time(seconds: 600), nil, false),
        Parts("Step-up", 3, .reps(10), .pair, true),
        Parts("Thoracic rotation", 1, .reps(10), nil, true),
        Parts("Triceps extension", 3, .reps(12), .single, false),
        Parts("Turkish get-up", 3, .reps(1), .single, true),
        Parts("Two-arm dumbbell row", 3, .reps(10), .pair, false),
        Parts("Waiter carry", 3, .time(seconds: 30), .single, true),
        Parts("Walking", 1, .distance(Distance(1, .miles)), nil, false),
        Parts("Walking lunge", 3, .reps(10), .pair, true),
        Parts("World\u{2019}s greatest stretch", 1, .reps(5), nil, true),
    ]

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

    @Test("The totals: 57 reps, 19 time, 4 distance; 8 one weight, 17 pairs, 6 bars; 18 per side")
    func totals() {
        let all = Exercise.builtIn
        #expect(all.count { $0.settings.measure == .reps } == 57)
        #expect(all.count { $0.settings.measure == .time } == 19)
        #expect(all.count { $0.settings.measure == .distance } == 4)
        #expect(all.count { $0.load == .single } == 8)
        #expect(all.count { $0.load == .pair } == 17)
        #expect(all.count { $0.load == .bar } == 6)
        #expect(all.count { $0.load == nil } == 49)
        #expect(all.count(where: \.isPerSide) == 18)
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
            if exercise.load == .single || exercise.load == .pair {
                #expect(exercise.startsAt != nil, "\(exercise.name)")
            }
            if exercise.load == .bar, let pounds, let kilograms {
                // The bar, and a pair of plates or none: 5 lb or 2.5 kg each at the lightest.
                #expect(pounds.amount >= 45, "\(exercise.name)")
                #expect((pounds.amount - 45).truncatingRemainder(dividingBy: 10) == 0)
                #expect(kilograms.amount >= 20, "\(exercise.name)")
                #expect((kilograms.amount - 20).truncatingRemainder(dividingBy: 5) == 0)
            }
            if let pounds, let kilograms, exercise.load != .bar {
                #expect(pounds.amount.truncatingRemainder(dividingBy: 5) == 0, "\(exercise.name)")
                // Dumbbells come in 2 kg steps, kettlebells in 4; a medicine ball starts at 4.
                let kilogramStep: Double = exercise.equipment.contains(.kettlebell) ? 4 : 2
                #expect(
                    kilograms.amount.truncatingRemainder(dividingBy: kilogramStep) == 0,
                    "\(exercise.name)",
                )
            }
            let hasBarbell = exercise.equipment.contains(.barbell)
            #expect((exercise.load == .bar) == hasBarbell, "\(exercise.name)")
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
