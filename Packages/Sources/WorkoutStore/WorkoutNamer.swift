import Foundation

/// Names a workout from its exercises: for what they work, from their tags, in the workout's own
/// style. Written in code: Apple's on-device model, given the same tags, named workouts less
/// sharply and less honestly. A pure function of the exercises and the workout's id, so a name
/// needs no storing: the same workout gets the same name again.
public struct WorkoutNamer: Sendable {
    private let usesTags: Bool

    /// Longer than this, a name doesn't fit one line of the title.
    static let longestName = 20

    /// Names for what the exercises work, from their tags.
    public static let standard = Self(usesTags: true)

    /// Muscle-group names only: "Legs", "Chest and back", "Full body". The same for every
    /// workout, where `standard`'s style follows the workout's id.
    public static let muscleGroupsOnly = Self(usesTags: false)

    /// A name for these exercises, or nil for none. `workout` sets the name's style, so each
    /// workout keeps its own as its exercises change, and different workouts differ.
    public func name(for exercises: [Exercise], of workout: Workout.ID) -> String? {
        let unique = Self.unique(exercises)
        guard let fallback = MuscleGroup.workoutName(for: unique.flatMap(\.muscleGroups)) else {
            return nil
        }
        guard usesTags else { return fallback }
        let focus = WorkoutFocus(of: unique)
        let style = NameStyle(of: workout)
        guard let picked = style.pick(focus.names(for: unique)) else { return fallback }
        return focus.checked(picked, against: unique)
    }

    /// The name a workout shows: the one chosen, else the one made from its exercises, else
    /// nil for New workout.
    public func shownName(of workout: Workout) -> String? {
        workout.name.isEmpty
            ? name(for: workout.exercises.map(\.exercise), of: workout.id)
            : workout.name
    }

    /// What a workout with no name to show is called.
    public static let unnamed = String(localized: "New workout")

    /// A workout's name where workouts are listed: the name it shows, else New workout.
    public func listedName(of workout: Workout) -> String {
        shownName(of: workout) ?? Self.unnamed
    }

    /// The workouts whose listed names, chosen or made, contain the query, in order, by the
    /// exercise search's folding (`matching(_:name:)`); the exercises in them are not searched.
    public func workouts(_ workouts: [Workout], matching query: String) -> [Workout] {
        workouts.matching(query, name: listedName(of:))
    }

    /// The name the Create row under `workouts` gives a new one for a search of `query`, as an
    /// exercise's (`ExerciseList.createdName(from:)`, `offersCreate(for:)`): what is typed, or nil,
    /// for no row, when one of them shows exactly that name. With nothing typed it is empty, a
    /// workout made with no name, if the list offers one, as under a filter.
    public func createdName(
        from query: String,
        among workouts: [Workout],
        offersUnnamed: Bool,
    ) -> String? {
        let typed = ExerciseList.createdName(from: query)
        guard !typed.isEmpty else { return offersUnnamed ? typed : nil }
        return isName(typed, among: workouts.lazy.map(listedName(of:))) ? nil : typed
    }

    private static func unique(_ exercises: [Exercise]) -> [Exercise] {
        var seen = Set<Exercise.ID>()
        return exercises.filter { seen.insert($0.id).inserted }
    }
}

extension WorkoutSession {
    /// Its workout's name as it was then, New workout for one with none.
    public var listedName: String {
        workoutName.isEmpty ? WorkoutNamer.unnamed : workoutName
    }
}
