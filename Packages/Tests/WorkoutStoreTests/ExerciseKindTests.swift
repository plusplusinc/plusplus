import Foundation
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// An exercise's kind as Customize sets it: a created exercise of a kind, or a built-in
/// customized to one, acts as a built-in of that kind does everywhere the kind is read.
@Suite("Exercise kind")
struct ExerciseKindTests {
    private static func created(
        _ name: String,
        _ groups: Set<MuscleGroup>,
        _ kind: ExerciseKind,
    ) -> Exercise {
        Exercise(created: CreatedExercise(
            name: name,
            muscleGroups: groups,
            kind: kind,
            measure: .time,
        ))
    }

    private static let stretches = [
        created("Couch stretch", [.legs], .mobility),
        created("Frog stretch", [.legs], .mobility),
        created("Ninety-ninety", [.legs], .mobility),
    ]

    @Test("A created exercise reads Strength unless set otherwise, and reads the kind it is set to")
    func createdReadsItsKind() {
        #expect(Exercise(created: CreatedExercise(name: "Made up", muscleGroups: [.back])).kind
            == .strength)
        for kind in ExerciseKind.allCases {
            let exercise = Self.created("Made up", [.back], kind)
            #expect(exercise.kind == kind)
            #expect(exercise.settings.kind == kind)
            #expect(exercise.isStretch == (kind == .mobility))
        }
    }

    @Test("A created stretch rests as a built-in stretch does: not at all")
    func createdStretchRests() throws {
        let builtIn = try Exercise.builtIn(named: "Hamstring stretch")
        for target in [SetTarget.time(seconds: 30), .reps(10)] {
            let stretch = Self.created("Couch stretch", [.legs], .mobility)
            #expect(stretch.defaultRest(for: target) == builtIn.defaultRest(for: target))
            #expect(stretch.defaultRest(for: target) == 0)
        }
        // Conditioning keeps the rest its groups give, as strength does.
        #expect(Self.created("Sled push", [.legs], .conditioning).defaultRest(for: .reps(10))
            == Self.created("Sled push", [.legs], .strength).defaultRest(for: .reps(10)))
    }

    @Test("A workout of created stretches reads Mobility, is Flexibility, and is named for it")
    func workoutOfCreatedStretches() {
        let workout = Workout(exercises: Self.stretches.map {
            WorkoutExercise(exercise: $0, weightUnit: .pounds)
        })
        #expect(workout.summary?.kind.name == "Mobility")
        #expect(HealthActivity(exercises: Self.stretches) == .flexibility)
        #expect(WorkoutFocus(of: Self.stretches) == .mobility(.lowerBody))
        let conditioning = [
            Self.created("Sled push", [.legs], .conditioning),
            Self.created("Battle ropes", [.shoulders], .conditioning),
        ]
        #expect(HealthActivity(exercises: conditioning) == .highIntensityIntervals)
    }

    @Test("A created stretch of no group, or of groups in two regions, stretches the whole body")
    func wholeBodyStretch() {
        let stretch = Self.created("Corpse pose", [], .mobility)
        #expect(WorkoutFocus(of: [stretch]) == .mobility(.wholeBody))
        let both = Self.created("Lunge and reach", [.legs, .chest], .mobility)
        #expect(WorkoutFocus(of: [both]) == .mobility(.wholeBody))
        let upper = Self.created("Doorway stretch", [.chest, .shoulders], .mobility)
        #expect(WorkoutFocus(of: [upper]) == .mobility(.upperBody))
    }

    @Test("Add exercise's Kind filter lists created exercises under the kind they are set to")
    func filterListsCreatedByKind() {
        let list = ExerciseList(
            created: [
                CreatedExercise(name: "Couch stretch", muscleGroups: [.legs], kind: .mobility),
                CreatedExercise(name: "Sled push", muscleGroups: [.legs], kind: .conditioning),
            ],
            customizations: [],
        )
        let stretches = list.filtered(by: ExerciseFilter(kind: .mobility), matching: "")
        #expect(stretches.matches.map(\.name).contains("Couch stretch"))
        #expect(!stretches.matches.map(\.name).contains("Sled push"))
        let strength = list.filtered(by: ExerciseFilter(kind: .strength), matching: "")
        #expect(!strength.matches.map(\.name).contains("Couch stretch"))
    }

    @Test("A built-in set to Conditioning counts as conditioning, keeps its other tags, and clears")
    func builtInKindCustomized() throws {
        let bench = try Exercise.builtIn(named: "Barbell bench press")
        var settings = bench.settings
        settings.kind = .conditioning
        #expect(Customization(of: bench, to: settings).changed == [.kind])
        #expect(
            settings.changes(from: bench.settings, equipment: .builtIn)
                == ["Kind set to Conditioning"],
        )
        let list = ExerciseList.builtIn.customizing(bench.id, to: settings)
        let customized = try #require(list.exercise(id: bench.id))
        #expect(customized.kind == .conditioning)
        #expect(customized.tags.movement == bench.tags.movement)
        #expect(customized.tags.primary == bench.tags.primary)
        #expect(list.clearingCustomizations(bench.id).exercise(id: bench.id) == bench)
    }

    @Test("A balance built-in keeps its balance tag until its kind changes")
    func balanceStaysUntilChanged() throws {
        let board = try Exercise.builtIn(named: "Balance board hold")
        #expect(board.tags.kind == .balance)
        #expect(board.settings.kind == .strength)
        var settings = board.settings
        settings.name = "Board hold"
        let renamed = Exercise(builtIn: board, customized: Customization(of: board, to: settings))
        #expect(renamed.tags.kind == .balance)
        settings.kind = .mobility
        let stretch = Exercise(builtIn: board, customized: Customization(of: board, to: settings))
        #expect(stretch.isStretch)
        #expect(stretch.defaultRest(for: .time(seconds: 30)) == 0)
    }

    @Test("A bike ride set to Mobility rests none, not the minute it ships with")
    func mobilityDropsShippedRest() throws {
        let ride = try Exercise.builtIn(named: "Stationary bike ride")
        var settings = ride.settings
        settings.kind = .mobility
        let stretch = Exercise(builtIn: ride, customized: Customization(of: ride, to: settings))
        #expect(WorkoutExercise(exercise: stretch, weightUnit: .pounds).rest == 0)
    }

    @Test("Mobility is stored as \"stretch\", the string stores written before its rename hold")
    func mobilityStoredAsStretch() throws {
        let stored = StoredExercise(id: CreatedExercise.newID())
        stored.name = "Couch stretch"
        stored.muscleGroups = "legs"
        stored.kind = "stretch"
        var read = try #require(stored.created)
        #expect(read.kind == .mobility)
        read.kind = .strength
        stored.write(read)
        read.kind = .mobility
        stored.write(read)
        #expect(stored.kind == "stretch")
    }

    @Test("A stored kind this build doesn't know reads Strength, or, customized, as shipped")
    func unknownStoredKind() throws {
        let created = StoredExercise(id: CreatedExercise.newID())
        created.name = "From the future"
        created.muscleGroups = "back"
        created.kind = "yoga"
        var read = try #require(created.created)
        #expect(read.kind == .strength)
        // A save of another setting keeps the kind as the newer version wrote it.
        read.name = "Renamed"
        created.write(read)
        #expect(created.kind == "yoga")
        read.kind = .conditioning
        created.write(read)
        #expect(created.kind == "conditioning")

        let stretch = try Exercise.builtIn(named: "Hamstring stretch")
        let customized = StoredCustomization(exerciseID: stretch.id)
        customized.changed = "kind,name"
        customized.name = "Hammy"
        customized.muscleGroups = "legs"
        customized.kind = "yoga"
        let customization = customized.customization
        #expect(customization.changed == [.name])
        #expect(Exercise(builtIn: stretch, customized: customization).kind == .mobility)
        customized.write(customization, at: .now)
        #expect(customized.kind == "yoga")
    }
}
