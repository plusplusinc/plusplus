import Foundation
import Testing
@testable import WorkoutStore

/// The type Apple Health gets for a workout: by the kind most of its exercises are, and for
/// strength by how many of its strength exercises hold a weight.
@Suite("Health activity")
struct HealthActivityTests {
    @Test("Each workout's type follows its exercises", arguments: [
        // Mostly weights, and an even split.
        (["Goblet squat", "Barbell back squat", "Push-up"], HealthActivity.traditionalStrength),
        (["Goblet squat", "Push-up"], .traditionalStrength),
        // Mostly bodyweight: a pull-up's bar, a band, and a balance board hold no weight.
        (["Push-up", "Pull-up", "Goblet squat"], .functionalStrength),
        (["Band pull-apart", "Face pull", "Balance board hold"], .functionalStrength),
        // Conditioning and stretching.
        (["Jumping jacks", "Burpee", "Goblet squat"], .highIntensityIntervals),
        (["Hamstring stretch", "Pigeon stretch", "Calf stretch"], .flexibility),
        // The bike or the rope alone, and the two together.
        (["Stationary bike ride"], .cycling),
        (["Jump rope"], .jumpRope),
        (["Stationary bike ride", "Jump rope"], .highIntensityIntervals),
        // A run, a row, and a ride on either bike.
        (["Running"], .running),
        (["Walking"], .walking),
        (["Walking", "Running"], .running),
        (["Treadmill run", "Treadmill walk"], .running),
        (["Treadmill walk", "Walking"], .walking),
        (["Elliptical"], .elliptical),
        (["Stair climber"], .stairClimbing),
        (["Elliptical", "Stair climber"], .highIntensityIntervals),
        (["Rowing", "Hamstring stretch"], .rowing),
        (["Cycling"], .cycling),
        (["Cycling", "Stationary bike ride"], .cycling),
        (["Running", "Rowing"], .highIntensityIntervals),
        // Nothing at all.
        ([], .traditionalStrength),
    ])
    func byKind(names: [String], activity: HealthActivity) throws {
        #expect(try HealthActivity(exercises: Exercise.builtIn(named: names)) == activity)
    }

    @Test(
        "A workout mixing kinds goes by the kind most of it is, a tie by Strength first",
        arguments: [
            // Strength with a stretch to end: the stretch leaves the weights' share alone.
            (
                ["Goblet squat", "Push-up", "Pull-up", "Hamstring stretch"],
                HealthActivity.functionalStrength,
            ),
            (
                [
                    "Barbell back squat",
                    "Barbell bench press",
                    "Hamstring stretch",
                    "Pigeon stretch",
                ],
                .traditionalStrength,
            ),
            // A kettlebell swing is conditioning, so its weight doesn't count toward strength's.
            (["Kettlebell swing", "Burpee", "Push-up", "Pull-up"], .functionalStrength),
            (["Burpee", "Hamstring stretch"], .highIntensityIntervals),
            // A stretch after a ride leaves it a ride; a lift beside one is strength.
            (["Stationary bike ride", "Hamstring stretch"], .cycling),
            (["Stationary bike ride", "Goblet squat"], .traditionalStrength),
        ],
    )
    func mixed(names: [String], activity: HealthActivity) throws {
        #expect(try HealthActivity(exercises: Exercise.builtIn(named: names)) == activity)
    }

    @Test("An exercise in three rows counts three times, on the row and in Health alike")
    func repeatedExercise() throws {
        // Counted once per exercise, this would be strength: Push-up and Pull-up against Burpee.
        let names = ["Burpee", "Burpee", "Burpee", "Push-up", "Pull-up"]
        let workout = try Workout(exercises: names.map { try WorkoutExercise.builtIn($0) })
        let logged = LogFixture.workoutSession(daysAgo: 0, workout.exercises.map {
            LogFixture.set($0.exercise.id, .reps(10), row: $0.id)
        })
        #expect(workout.summary?.kind == .conditioning)
        #expect(HealthActivity(logged: logged.sets, in: .builtIn) == .highIntensityIntervals)
    }

    @Test("A finished workout's type counts each row it logged once, the deleted left out")
    func fromLogged() {
        func set(_ id: String, round: Int = 1, row: UUID = UUID()) -> LoggedSet {
            LogFixture.set(id, round: round, .reps(10), row: row)
        }
        // Push-up's three sets in one row count once, so the kettlebell holds half:
        // traditional. Counted by set it would be functional. The deleted exercise would tip
        // it either way.
        let pushUps = UUID()
        let logged = LogFixture.workoutSession(daysAgo: 0, [
            set("push-up", round: 1, row: pushUps),
            set("push-up", round: 2, row: pushUps),
            set("push-up", round: 3, row: pushUps),
            set("goblet-squat"),
            set("created:gone"),
        ])
        #expect(HealthActivity(logged: logged.sets, in: .builtIn) == .traditionalStrength)
    }

    @Test("Indoors unless a run or a bicycle ride is among what was logged", arguments: [
        (["push-up", "stationary-bike-ride"], true),
        (["rowing"], true),
        (["treadmill-run", "treadmill-walk", "elliptical"], true),
        (["running"], false),
        (["cycling"], false),
        (["running", "cycling"], false),
        (["push-up", "pull-up", "running"], false),
    ])
    func indoors(ids: [Exercise.ID], isIndoors: Bool) throws {
        var finished = LogFixture.workoutSession(
            daysAgo: 0,
            ids.map { LogFixture.set($0, .time(seconds: 600)) },
        )
        finished.endedAt = finished.startedAt + 1200
        #expect(try HealthWorkout(finished, in: .builtIn).isIndoors == isIndoors)
    }

    /// What Health gets for the built-in `id` alone, moved onto `equipment` in Customize.
    private static func health(
        _ id: Exercise.ID,
        on equipment: Set<Equipment>,
    ) throws -> HealthWorkout {
        let shipped = try #require(Exercise.builtIn(id: id))
        var settings = shipped.settings
        settings.equipment = equipment
        let list = ExerciseList(
            created: [],
            customizations: [Customization(of: shipped, to: settings)],
        )
        var finished = LogFixture.workoutSession(
            daysAgo: 0,
            [LogFixture.set(id, .time(seconds: 600))],
        )
        finished.endedAt = finished.startedAt + 1200
        return try HealthWorkout(finished, in: list)
    }

    @Test("A built-in's type goes by the equipment it has now, not what it shipped with")
    func movedEquipment() throws {
        #expect(try Self.health("burpee", on: [.exerciseBike]).activity == .cycling)
        #expect(try Self.health("stationary-bike-ride", on: []).activity == .highIntensityIntervals)
        #expect(try Self.health("rowing", on: []).activity == .highIntensityIntervals)
        #expect(try Self.health("running", on: [.exerciseBike]).activity == .cycling)
    }

    @Test("Indoors goes by the same equipment as the type")
    func movedIndoors() throws {
        #expect(try Self.health("running", on: [.exerciseBike]).isIndoors)
        #expect(try Self.health("running", on: [.treadmill]).isIndoors)
        #expect(try !Self.health("cycling", on: []).isIndoors)
        #expect(try Self.health("cycling", on: [.exerciseBike]).isIndoors)
        #expect(try !Self.health("stationary-bike-ride", on: [.bicycle]).isIndoors)
    }

    @Test(
        "Someone's own Running, or Rowing machine, is not the built-in of that name",
    )
    func sameNames() {
        let piece = CreatedEquipment(name: "Rowing machine")
        let own = CreatedExercise(
            name: "Running",
            muscleGroups: [.legs],
            kind: .conditioning,
            measure: .time,
        )
        let row = CreatedExercise(
            name: "Rowing",
            muscleGroups: [.legs],
            equipment: [piece.id],
            kind: .conditioning,
            measure: .time,
        )
        let list = ExerciseList(created: [own, row], equipment: EquipmentList(created: [piece]))
        for id in [own.id, row.id] {
            let logged = [LogFixture.set(id, .time(seconds: 600))]
            #expect(HealthActivity(logged: logged, in: list) == .highIntensityIntervals)
        }
    }

    @Test("A stored type reads back by its raw string, an unknown one as none")
    func rawValues() {
        // The strings stored: a renamed case would read every workout stored before as none.
        let stored: [String: HealthActivity] = [
            "traditionalStrength": .traditionalStrength,
            "functionalStrength": .functionalStrength,
            "highIntensityIntervals": .highIntensityIntervals,
            "cycling": .cycling,
            "running": .running,
            "rowing": .rowing,
            "jumpRope": .jumpRope,
            "flexibility": .flexibility,
        ]
        for (raw, activity) in stored {
            #expect(activity.rawValue == raw)
            #expect(HealthActivity(rawValue: raw) == activity)
        }
        #expect(HealthActivity(rawValue: "swimming") == nil)
    }
}
