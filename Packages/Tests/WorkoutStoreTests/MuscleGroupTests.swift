import Testing
@testable import WorkoutStore

@Suite("Muscle groups")
struct MuscleGroupTests {
    @Test("Every built-in has the muscle group the table gives it")
    func builtInGroups() {
        let expected: [MuscleGroup: Set<String>] = [
            .chest: [
                "Dumbbell fly", "Push-up", "Ring push-up", "Dumbbell bench press",
                "Incline dumbbell press", "Barbell bench press", "Ring dip",
                "Doorway chest stretch", "Incline push-up", "Decline push-up",
            ],
            .back: [
                "Band-assisted pull-up", "Two-arm dumbbell row", "Band lat pulldown", "Band row",
                "Pull-up", "Chin-up", "Inverted row", "Dumbbell row", "Barbell row", "Dead hang",
                "Child\u{2019}s pose", "Cat-cow", "Thoracic rotation", "Farmer\u{2019}s carry",
            ],
            .shoulders: [
                "Overhead press", "Barbell overhead press", "Lateral raise", "Face pull",
                "Band pull-apart", "Cross-body shoulder stretch", "Band shoulder dislocate",
                "Incline reverse fly", "Band external rotation", "Band internal rotation",
                "Forward arm circles", "Backward arm circles", "Waiter carry",
            ],
            .arms: ["Skull crusher", "Biceps curl", "Hammer curl", "Triceps extension"],
            .legs: [
                "Hip thrust", "Walking", "Dumbbell goblet squat", "Goblet squat",
                "Barbell back squat", "Bulgarian split squat", "Reverse lunge", "Step-up",
                "Calf raise", "Romanian deadlift", "Barbell deadlift", "Kettlebell swing",
                "Glute bridge", "Balance board hold", "Kneeling hip flexor stretch",
                "Hamstring stretch", "Pigeon stretch", "Calf stretch",
                "World\u{2019}s greatest stretch", "Walking lunge", "Bodyweight squat", "Inchworm",
                "Jumping jacks", "Burpee", "Medicine ball toss", "Jump rope",
                "Stationary bike ride", "Running", "Cycling", "Rowing",
            ],
            .core: [
                "Lying leg raise", "Crunch", "Plank", "Side plank", "Dead bug",
                "Hanging knee raise", "Pallof press", "Turkish get-up", "Mountain climber",
            ],
        ]
        #expect(Exercise.builtIn.allSatisfy { $0.muscleGroups.count == 1 })
        let actual = Dictionary(uniqueKeysWithValues: MuscleGroup.allCases.map { group in
            (group, Set(Exercise.builtIn.filter { $0.muscleGroups == [group] }.map(\.name)))
        })
        #expect(actual == expected)
    }

    @Test("Every built-in's group is one its own primary muscles belong to")
    func groupFromPrimaryMuscles() {
        for exercise in Exercise.builtIn {
            let primary = Set(exercise.tags.primary.map(\.group))
            #expect(
                exercise.muscleGroups.isSubset(of: primary),
                "\(exercise.name) is \(exercise.muscleGroups), its primary muscles \(primary)",
            )
        }
    }

    @Test("Every muscle group has a display name, in body order")
    func names() {
        #expect(MuscleGroup.allCases.map(\.name) == [
            "Chest", "Back", "Shoulders", "Arms", "Legs", "Core",
        ])
    }

    @Test("No groups have no name")
    func noGroups() {
        #expect(MuscleGroup.workoutName(for: []) == nil)
    }

    @Test("One group is its name, however many exercises work it")
    func oneGroup() {
        #expect(MuscleGroup.workoutName(for: [.legs]) == "Legs")
        #expect(MuscleGroup.workoutName(for: [.legs, .legs, .legs]) == "Legs")
    }

    @Test("Two groups are named in body order, not the order they were added")
    func twoGroups() {
        #expect(MuscleGroup.workoutName(for: [.chest, .back]) == "Chest and back")
        #expect(MuscleGroup.workoutName(for: [.back, .chest]) == "Chest and back")
        #expect(MuscleGroup.workoutName(for: [.core, .legs, .core]) == "Legs and core")
    }

    @Test("Three or more groups are Full body")
    func manyGroups() {
        #expect(MuscleGroup.workoutName(for: [.chest, .back, .legs]) == "Full body")
        #expect(MuscleGroup.workoutName(for: MuscleGroup.allCases) == "Full body")
    }
}
