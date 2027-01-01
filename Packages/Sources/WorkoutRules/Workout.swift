import Foundation

/// A workout as the app works with it: a value, saved through `Store`.
public struct Workout: Identifiable, Equatable, Sendable {
    public let id: UUID
    /// The name the user chose; empty when they haven't.
    public var name: String
    public var exercises: [WorkoutExercise]
    /// The sections the exercises are split into, in order, the empty ones too; none in a workout
    /// without them (`normalizeSections()`).
    public var sections: [WorkoutSection]
    /// How many of its stored rows this build can't read, left out of `exercises` and kept by
    /// its saves (`Store.writeRows`).
    let unreadableCount: Int

    public init(
        id: UUID = UUID(),
        name: String = "",
        exercises: [WorkoutExercise] = [],
        sections: [WorkoutSection] = [],
        unreadableCount: Int = 0,
    ) {
        self.id = id
        self.name = name
        self.exercises = exercises
        self.sections = sections
        self.unreadableCount = unreadableCount
    }

    /// Nothing to show: no name and no exercise this build can read. It may still hold one it
    /// can't, so what is stored, listed, or replaced goes by `holdsNothing`.
    public var isEmpty: Bool {
        name.isEmpty && exercises.isEmpty
    }

    /// Nothing the user put there, the exercises this build can't read counted. Never stored.
    public var holdsNothing: Bool {
        Self.holdsNothing(name: name, rowCount: exercises.count + unreadableCount)
    }

    /// The one rule for a workout with nothing in it, which the store asks of its rows too: no
    /// name and no rows, readable or not.
    package static func holdsNothing(name: String, rowCount: Int) -> Bool {
        name.isEmpty && rowCount == 0
    }
}
