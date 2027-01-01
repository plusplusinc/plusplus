import Foundation

/// An exercise as it appears in a workout. Its own id is what lets the same exercise appear
/// more than once, each row its own, and keeps a row the same row across launches.
public struct WorkoutExercise: Identifiable, Equatable, Sendable {
    public let id: UUID
    /// What the row is of. A swap puts another in its place, the row staying the same row
    /// (`Workout.swap(_:for:in:)`).
    public internal(set) var exercise: Exercise
    /// This row's values, its own: one workout's edit never changes another's. It starts at the
    /// ones its exercise was last used at (`Exercise.startingPlan(in:lastSet:lastLogged:on:)`).
    public var plan: ExercisePlan
    /// The superset the row is in, shared by the rows next to it in the same one; nil for a
    /// plain row. `Workout` keeps supersets whole and at least two rows long.
    public var supersetID: UUID?
    /// The superset's own rest after each round, the same on every member, while Auto derived
    /// from the members; Auto, never set, on a plain row.
    public var roundRest: Rest
    /// The sets its row has beyond the ones planned here, where this is a part of it to edit
    /// (`WorkoutParts.editable(_:)`), so its sets stop where the row's would.
    var setsElsewhere = 0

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
    /// or, for one with none, in `weightUnit`, the app's, which it then reads in; a distance in
    /// the unit that goes with it.
    public init(id: UUID = UUID(), exercise: Exercise, weightUnit: WeightUnit) {
        let exercise = exercise.weighed(in: exercise.weightUnit ?? weightUnit)
            .measured(in: exercise.distanceUnit ?? exercise.course.unit(app: weightUnit))
        self.init(id: id, exercise: exercise, plan: exercise.defaultPlan(in: weightUnit))
    }
}
