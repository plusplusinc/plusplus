/// The stored shape of a workout, `Workout`, and of its rows. The class names will be CloudKit
/// record types once sync is on, so they are final now. Every rule in swiftdata.md holds:
/// defaults or optionals, nothing unique, an optional relationship with an inverse.
typealias StoredWorkout = StoreSchemaV32.StoredWorkout
typealias StoredWorkoutExercise = StoreSchemaV32.StoredWorkoutExercise
