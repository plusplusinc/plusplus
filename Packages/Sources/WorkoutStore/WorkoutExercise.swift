import Foundation

/// An exercise as it appears in a workout. Its own id is what lets the same exercise appear
/// more than once, each row its own, and keeps a row the same row across launches.
public struct WorkoutExercise: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let exercise: Exercise
    /// This row's values, its own: one workout's edit never changes another's. It starts at the
    /// ones its exercise was last used at (`Exercise.startingPlan(in:lastSet:lastLogged:on:)`).
    public var plan: ExercisePlan
    /// The superset the row is in, shared by the rows next to it in the same one; nil for a
    /// plain row. `Workout` keeps supersets whole and at least two rows long.
    public var supersetID: UUID?
    /// The superset's own rest after each round, the same on every member, while Auto derived
    /// from the members; Auto, never set, on a plain row.
    public var roundRest: Rest

    public init(
        id: UUID = UUID(),
        exercise: Exercise,
        plan: ExercisePlan,
        supersetID: UUID? = nil,
        roundRest: Rest = .neverSet,
    ) {
        self.id = id
        self.exercise = exercise
        self.plan = plan
        self.supersetID = supersetID
        self.roundRest = roundRest
    }

    /// A row at its exercise's defaults, as one never used starts, a weight in the exercise's unit
    /// or, for one with none, in `weightUnit`, the app's, which it then reads in.
    public init(id: UUID = UUID(), exercise: Exercise, weightUnit: WeightUnit) {
        let weighed = exercise.weighed(in: exercise.weightUnit ?? weightUnit)
        self.init(id: id, exercise: weighed, plan: weighed.defaultPlan(in: weightUnit))
    }
}
