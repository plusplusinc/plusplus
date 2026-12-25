import Foundation
import Testing
@testable import WorkoutStore

/// Sets planned and logged by distance: how far reads, steps, starts, rests, and is estimated.
@Suite("Distance")
struct DistanceTests {
    static let locale = Locale(identifier: "en_US")

    static func list(_ unit: WeightUnit) -> ExerciseList {
        ExerciseList(created: [], equipment: EquipmentList(appWeightUnit: unit))
    }

    /// A new row of the built-in `id` with `unit` the app's.
    static func row(_ id: Exercise.ID, in unit: WeightUnit) throws -> WorkoutExercise {
        try WorkoutExercise(
            exercise: #require(list(unit).exercise(id: id)),
            weightUnit: unit,
        )
    }

    @Test("Each starts in miles or kilometers with the app's unit, a rower always in meters")
    func starts() throws {
        let starts: [Exercise.ID: [WeightUnit: Distance]] = [
            "running": [.pounds: Distance(1, .miles), .kilograms: Distance(2, .kilometers)],
            "cycling": [.pounds: Distance(5, .miles), .kilograms: Distance(10, .kilometers)],
            "rowing": [.pounds: Distance(500, .meters), .kilograms: Distance(500, .meters)],
        ]
        for (id, inUnits) in starts {
            for (unit, distance) in inUnits {
                let row = try Self.row(id, in: unit)
                #expect(row.plan.target == .distance(distance), "\(id) in \(unit)")
                #expect(row.plan.sets == 1)
                #expect(row.rest == 60)
            }
        }
    }

    @Test("A distance reads in its unit, in a row, large, dialed, and spoken")
    func text() throws {
        var run = try Self.row("running", in: .pounds)
        #expect(run.label(of: .target) == "Distance")
        #expect(run.detailParts(locale: Self.locale) == ["1\u{a0}mi"])
        #expect(run.spokenDetail(locale: Self.locale) == "1 mile")
        #expect(run.dialedValue(of: .target, locale: Self.locale) == "1.0\u{a0}mi")
        run.plan.sets = 4
        run.plan.target = .distance(Distance(1.5, .miles))
        #expect(run.detailParts(locale: Self.locale) == ["4\u{a0}×\u{a0}1.5\u{a0}mi"])
        #expect(run.spokenDetail(locale: Self.locale) == "4 sets of 1.5 miles")
        #expect(run.value(of: .target, locale: Self.locale) == "1.5\u{a0}mi")
        #expect(run.spokenValue(of: .target, locale: Self.locale) == "1.5 miles")
        let row = Distance(2000, .meters)
        #expect(row.text(locale: Self.locale) == "2,000\u{a0}m")
        #expect(row.text(dialed: true, locale: Self.locale) == "2,000\u{a0}m")
        #expect(row.spokenText(locale: Self.locale) == "2,000 meters")
    }

    @Test("A step is a tenth of a mile or a kilometer, or 50 m, and stops at its ends")
    func steps() throws {
        var run = try Self.row("running", in: .pounds)
        run.step(.target, by: .up)
        #expect(run.plan.target == .distance(Distance(1.1, .miles)))
        for _ in 1 ... 3 {
            run.step(.target, by: .up)
        }
        #expect(run.plan.target == .distance(Distance(1.4, .miles)))
        run.plan.target = .distance(Distance(3.11, .miles))
        run.step(.target, by: .down)
        #expect(run.plan.target == .distance(Distance(3.1, .miles)))
        run.plan.target = .distance(Distance(0.1, .miles))
        #expect(!run.canStep(.target, by: .down))

        var rower = try Self.row("rowing", in: .pounds)
        rower.step(.target, by: .up)
        #expect(rower.plan.target == .distance(Distance(550, .meters)))
        rower.plan.target = .distance(Distance(50000, .meters))
        #expect(!rower.canStep(.target, by: .up))
    }

    @Test("Converted there and back, every distance is the one it was")
    func thereAndBack() {
        for tenths in 1 ... 500 {
            let miles = Distance(setting: Double(tenths) / 10, .miles)
            #expect(miles.shown(in: .kilometers).shown(in: .miles) == miles)
        }
    }

    @Test("Miles read in kilometers once the app does, and stay miles until the distance is edited")
    func otherUnit() throws {
        let miles = try Workout(exercises: [Self.row("running", in: .pounds)])
        let row = miles.weighed(as: Self.list(.kilograms)).exercises[0]
        #expect(row.value(of: .target, locale: Self.locale) == "1.61\u{a0}km")
        #expect(row.plan.target == .distance(Distance(1, .miles)))
        var sets = row
        sets.step(.sets, by: .up)
        #expect(sets.plan.target == .distance(Distance(1, .miles)))
        var up = row
        up.step(.target, by: .up)
        #expect(up.plan.target == .distance(Distance(1.7, .kilometers)))
    }

    @Test("Distances by set list with the unit once, and one moves alone")
    func bySet() throws {
        var run = try Self.row("running", in: .pounds)
        run.plan.sets = 3
        run.setVariable(true, .target)
        run.set(.target, round: 2, to: 1.5)
        run.step(.target, round: 3, by: .up)
        #expect(run.plan.distanceBySet == SetValues(isVariable: true, values: [1, 1.5, 1.1]))
        #expect(run.detailParts(locale: Self.locale) == ["1, 1.5, 1.1\u{a0}mi"])
        #expect(run.spokenDetail(locale: Self.locale) == "3 sets: 1, 1.5, and 1.1 miles")
        #expect(run.plannedNumbers(round: 2).target == .distance(Distance(1.5, .miles)))
    }

    @Test(
        "Only a run, a walk, a ride, and a row offer distance; a created exercise offers all three",
    )
    func measures() {
        let list = Self.list(.pounds)
        let offering = Exercise.builtIn
            .filter { list.measures(for: $0.id).contains(.distance) }
            .map(\.name)
        #expect(offering == [
            "Cycling", "Rowing", "Running", "Stationary bike ride", "Treadmill run",
            "Treadmill walk", "Walking",
        ])
        #expect(list.measures(for: "push-up") == [.reps, .time])
        #expect(list.measures(for: nil) == Measure.allCases)
        #expect(list.measures(for: CreatedExercise.newID()) == Measure.allCases)
    }

    @Test("A walk on a treadmill is taken at a walk's pace, a run at a run's")
    func treadmillPace() throws {
        let mile = SetTarget.distance(Distance(1, .miles))
        for (belt, ground) in [("Treadmill run", "Running"), ("Treadmill walk", "Walking")] {
            let belt = try Exercise.builtIn(named: belt)
            let ground = try Exercise.builtIn(named: ground)
            #expect(belt.estimatedSeconds(of: mile) == ground.estimatedSeconds(of: mile))
        }
    }

    @Test("The stationary bike stays timed, and by distance keeps the rest it shipped with")
    func stationaryBike() throws {
        let bike = try Exercise.builtIn(named: "Stationary bike ride")
        #expect(bike.settings.measure == .time)
        var settings = bike.settings
        settings.measure = .distance
        let list = Self.list(.pounds).customizing(bike.id, to: settings)
        let customized = try #require(list.exercise(id: bike.id))
        let row = WorkoutExercise(exercise: customized, weightUnit: .pounds)
        #expect(row.plan.target == .distance(Distance(5, .miles)))
        #expect(row.rest == 60)
    }

    @Test("A row with its machine taken off, or swapped for one's own, still reads in meters")
    func ownMachine() throws {
        let rowing = try Exercise.builtIn(named: "Rowing")
        var settings = rowing.settings
        settings.equipment = []
        let list = Self.list(.pounds).customizing(rowing.id, to: settings)
        let customized = try #require(list.exercise(id: rowing.id))
        let row = WorkoutExercise(exercise: customized, weightUnit: .pounds)
        #expect(row.plan.target == .distance(Distance(500, .meters)))
    }

    @Test("An automatic rest is about as long as the set, to a 15 s step, at most 10 minutes")
    func autoRest() {
        let sled = Exercise(created: CreatedExercise(
            name: "Sled push",
            muscleGroups: [.legs],
            measure: .distance,
        ))
        func rest(_ distance: Distance) -> Int {
            WorkoutExercise(
                exercise: sled,
                plan: ExercisePlan(sets: 2, target: .distance(distance)),
            ).rest
        }
        #expect(rest(Distance(0.2, .miles)) == 120)
        #expect(rest(Distance(1, .miles)) == 600)
        #expect(rest(Distance(10, .miles)) == 600)
    }

    @Test("A workout's length counts a run, a ride, and a row at an easy pace")
    func estimate() throws {
        for (id, seconds) in [("running", 604), ("cycling", 1448), ("rowing", 150)] {
            let workout = try Workout(exercises: [Self.row(id, in: .pounds)])
            #expect(workout.estimatedSeconds == seconds + LiveWorkout.startIn, "\(id)")
        }
        // As it reads beside the workout's name: three runs of 3 mi, 30 min each.
        var row = try Self.row("running", in: .pounds)
        row.plan.sets = 3
        row.plan.target = .distance(Distance(3, .miles))
        #expect(Workout(exercises: [row]).summary?.length == "95 min")
    }
}
