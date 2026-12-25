import Testing
@testable import WorkoutStore

@Suite("Muscle groups")
struct MuscleGroupTests {
    private static let expected: [MuscleGroup: Set<String>] = [
        .chest: [
            "Dumbbell fly", "Push-up", "Ring push-up", "Dumbbell bench press",
            "Incline dumbbell press",
            "Barbell bench press", "Ring dip", "Doorway chest stretch", "Incline push-up",
            "Decline push-up",
            "Knee push-up", "Diamond push-up", "Weighted push-up", "Dip", "Weighted dip",
            "Incline barbell bench press",
            "Dumbbell floor press", "Dumbbell pullover", "Band chest press",
            "Machine chest press",
            "Machine chest fly", "Cable chest fly", "Smith machine bench press",
        ],
        .back: [
            "Band-assisted pull-up", "Two-arm dumbbell row", "Band lat pulldown", "Band row",
            "Pull-up",
            "Chin-up", "Inverted row", "Dumbbell row", "Barbell row", "Dead hang",
            "Child\u{2019}s pose",
            "Cat-cow", "Thoracic rotation", "Farmer\u{2019}s carry", "Weighted pull-up",
            "Chest-supported dumbbell row",
            "T-bar row", "Kettlebell row", "Dumbbell shrug", "Spinal twist", "Lat pulldown",
            "Seated cable row",
            "Straight-arm pulldown", "Machine row", "Back extension",
        ],
        .shoulders: [
            "Overhead press", "Barbell overhead press", "Lateral raise", "Face pull",
            "Band pull-apart",
            "Cross-body shoulder stretch", "Band shoulder dislocate", "Incline reverse fly",
            "Band external rotation",
            "Band internal rotation", "Forward arm circles", "Backward arm circles",
            "Waiter carry",
            "Arnold press", "Push press", "Kettlebell overhead press",
            "Kettlebell clean and press",
            "Landmine press", "Pike push-up", "Band overhead press", "Front raise",
            "Bent-over reverse fly",
            "Machine shoulder press", "Smith machine overhead press", "Cable lateral raise",
            "Cable face pull",
            "Machine reverse fly",
        ],
        .arms: [
            "Skull crusher", "Biceps curl", "Hammer curl", "Triceps extension", "Barbell curl",
            "EZ-bar curl",
            "Preacher curl", "Band biceps curl", "Close-grip bench press",
            "EZ-bar skull crusher",
            "Triceps kickback", "Band triceps pushdown", "Bench dip", "Wrist curl",
            "Cable biceps curl",
            "Machine biceps curl", "Triceps pushdown", "Overhead cable triceps extension",
            "Machine triceps extension",
        ],
        .legs: [
            "Hip thrust", "Walking", "Dumbbell goblet squat", "Goblet squat", "Barbell back squat",
            "Bulgarian split squat", "Reverse lunge", "Step-up", "Calf raise",
            "Romanian deadlift",
            "Barbell deadlift", "Kettlebell swing", "Glute bridge", "Balance board hold",
            "Kneeling hip flexor stretch",
            "Hamstring stretch", "Pigeon stretch", "Calf stretch",
            "World\u{2019}s greatest stretch",
            "Walking lunge", "Bodyweight squat", "Inchworm", "Jumping jacks", "Burpee",
            "Medicine ball toss",
            "Jump rope", "Stationary bike ride", "Running", "Cycling", "Rowing",
            "Barbell front squat",
            "Barbell Romanian deadlift", "Sumo deadlift", "Trap bar deadlift", "Power clean",
            "Clean and jerk",
            "Barbell snatch", "Kettlebell deadlift", "Band deadlift",
            "Single-leg Romanian deadlift",
            "Dumbbell hip thrust", "Single-leg glute bridge", "Band squat", "Dumbbell thruster",
            "Split squat", "Lateral lunge", "Bodyweight lunge", "Pistol squat", "Nordic curl",
            "Bodyweight calf raise",
            "Wall sit", "Band lateral walk", "Box jump", "Wall ball", "Quad stretch",
            "Butterfly stretch",
            "Deep squat hold", "Hip switch", "Ankle rock", "Downward dog", "Leg press",
            "Hack squat",
            "Belt squat", "Smith machine squat", "Leg extension", "Seated leg curl",
            "Lying leg curl",
            "Hip abduction", "Hip adduction", "Seated calf raise", "Cable glute kickback",
            "Treadmill run",
            "Treadmill walk", "Elliptical", "Stair climber",
        ],
        .core: [
            "Lying leg raise", "Crunch", "Plank", "Side plank", "Dead bug", "Hanging knee raise",
            "Pallof press",
            "Turkish get-up", "Mountain climber", "Medicine ball slam", "Sit-up",
            "Bicycle crunch",
            "Russian twist", "Hollow hold", "Bird dog", "Hanging leg raise",
            "Captain\u{2019}s chair knee raise",
            "Ab wheel rollout", "Suitcase carry", "Cable crunch", "Machine crunch",
            "Cable woodchop",
        ],
    ]

    @Test("Every built-in has the muscle group the table gives it")
    func builtInGroups() {
        #expect(Exercise.builtIn.allSatisfy { $0.muscleGroups.count == 1 })
        let actual = Dictionary(uniqueKeysWithValues: MuscleGroup.allCases.map { group in
            (group, Set(Exercise.builtIn.filter { $0.muscleGroups == [group] }.map(\.name)))
        })
        #expect(actual == Self.expected)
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
