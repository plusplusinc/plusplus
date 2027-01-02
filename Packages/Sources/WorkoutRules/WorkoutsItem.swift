/// One entry of the Workouts list under its bar: a workout's row, the Create workout row, or an
/// "Also needs" heading.
public enum WorkoutsItem: Identifiable, Sendable {
    case workout(Workout)
    /// Create workout “…” with the `name` typed in search, or Create workout when it is empty.
    case create(name: String)
    case needs(Equipment)

    public enum Key: Hashable, Sendable {
        case workout(Workout.ID)
        case create
        case needs(Equipment)
    }

    public var id: Key {
        switch self {
        case let .workout(workout): .workout(workout.id)
        case .create: .create
        case let .needs(piece): .needs(piece)
        }
    }

    public var workout: Workout? {
        if case let .workout(workout) = self {
            workout
        } else {
            nil
        }
    }

    /// What the Create row reads, as Add exercise's.
    public static func createTitle(named name: String) -> String {
        name.isEmpty ? "Create workout" : "Create workout \u{201C}\(name)\u{201D}"
    }

    /// The matches, the Create row for the name
    /// `WorkoutNamer.createdName(from:among:offersUnnamed:)` gives, none for nil, then each
    /// section under its heading, as Add exercise lists its own: Create is the last of the
    /// matches, and the only row when nothing matches and nothing is a piece short.
    public static func items(_ filtered: FilteredWorkouts, creating name: String?) -> [Self] {
        let create: [Self] = name.map { [.create(name: $0)] } ?? []
        return filtered.matches.map(workout) + create + filtered.alsoNeeds.flatMap { section in
            [.needs(section.piece)] + section.items.map(Self.workout)
        }
    }
}
