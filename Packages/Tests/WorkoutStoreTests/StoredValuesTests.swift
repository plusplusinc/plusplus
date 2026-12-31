import Testing
@testable import WorkoutRules

/// The store writes these as text, so a phone's rows hold them as they shipped, and one renamed or
/// removed here reads back as unknown. `StoredNamesTests` does the same for the fields that hold
/// them. Add a new value to its list; never change one that has shipped.
@Suite("Stored values")
struct StoredValuesTests {
    @Test("Every built-in exercise that shipped is still found by its id")
    func exerciseIDs() {
        #expect(Set((Exercise.builtIn + Exercise.retired).map(\.id)) == [
            "backward-arm-circles", "balance-board-hold", "band-external-rotation",
            "band-internal-rotation", "band-pull-apart", "band-shoulder-dislocate",
            "barbell-back-squat", "barbell-bench-press", "barbell-deadlift",
            "barbell-overhead-press", "barbell-row", "biceps-curl", "bodyweight-squat",
            "bulgarian-split-squat", "burpee", "calf-raise", "calf-stretch", "cat-cow",
            "childs-pose", "chin-up", "cross-body-shoulder-stretch", "cycling", "dead-bug",
            "dead-hang", "decline-push-up", "doorway-chest-stretch", "dumbbell-bench-press",
            "dumbbell-row", "face-pull", "farmers-carry", "forward-arm-circles", "glute-bridge",
            "goblet-squat", "hammer-curl", "hamstring-stretch", "hanging-knee-raise", "inchworm",
            "incline-dumbbell-press", "incline-push-up", "incline-reverse-fly", "inverted-row",
            "jump-rope", "jumping-jacks", "kettlebell-swing", "kneeling-hip-flexor-stretch",
            "lateral-raise", "medicine-ball-toss", "mountain-climber", "overhead-press",
            "pallof-press", "pigeon-stretch", "plank", "pull-up", "push-up", "reverse-lunge",
            "ring-dip", "ring-push-up", "romanian-deadlift", "rowing", "running", "side-plank",
            "stationary-bike-ride", "step-up", "thoracic-rotation", "triceps-extension",
            "turkish-get-up", "waiter-carry", "walking-lunge", "walking-lunge-alternating",
            "worlds-greatest-stretch",
        ])
    }

    @Test("Every piece of equipment that shipped keeps its id")
    func equipmentIDs() {
        #expect(Set(Equipment.builtIn.map(\.rawValue)) == [
            "dumbbells", "kettlebell", "barbell", "medicine-ball", "bench", "band", "pull-up-bar",
            "rings", "balance-board", "exercise-bike", "jump-rope", "bicycle", "rowing-machine",
        ])
    }

    @Test("An exercise's settings keep the values they are stored as")
    func exerciseSettings() {
        #expect(MuscleGroup.allCases.map(\.rawValue).sorted()
            == ["arms", "back", "chest", "core", "legs", "shoulders"])
        #expect(ExerciseKind.allCases.map(\.rawValue).sorted()
            == ["conditioning", "strength", "stretch"])
        #expect(Measure.allCases.map(\.rawValue).sorted() == ["distance", "reps", "time"])
        #expect(Customization.Setting.allCases.map(\.rawValue).sorted()
            == ["equipment", "kind", "measure", "muscle-groups", "name", "per-side"])
        #expect(EquipmentProperty.weight.rawValue == "weight")
    }

    @Test("Units and sides keep the values they are stored as")
    func numbers() {
        #expect(WeightUnit.allCases.map(\.rawValue).sorted() == ["kg", "lb"])
        #expect(DistanceUnit.allCases.map(\.rawValue).sorted() == ["km", "m", "mi"])
        #expect(Side.allCases.map(\.rawValue).sorted() == ["left", "right"])
    }

    @Test("A routine's order still reads", arguments: [
        "loop", "shuffle",
    ])
    func ordering(stored: String) {
        #expect(Subroutine.Ordering(rawValue: stored) != nil)
    }

    @Test("A routine's choice of times still reads", arguments: ["constant", "variable"])
    func times(stored: String) {
        #expect(WorkoutTimes.Choice(rawValue: stored) != nil)
    }

    @Test("A workout's type in Apple Health still reads", arguments: [
        "traditionalStrength", "functionalStrength", "highIntensityIntervals", "cycling",
        "running", "rowing", "jumpRope", "flexibility",
    ])
    func healthActivity(stored: String) {
        #expect(HealthActivity(rawValue: stored) != nil)
    }
}
