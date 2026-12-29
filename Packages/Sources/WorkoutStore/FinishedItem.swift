import Foundation

/// A row of a finished workout's list: an exercise, and what was done of it.
public struct FinishedItem: Identifiable, Equatable, Sendable {
    /// The row it was done in, and the exercise, as a row can have changed to another midway.
    public struct Key: Hashable, Sendable {
        public let row: WorkoutExercise.ID
        public let exercise: Exercise.ID
    }

    public let id: Key
    public let name: String
    public let logged: LoggedExercise
    /// Whether it is in a superset with the one after it.
    public internal(set) var joinsNext: Bool
}

extension WorkoutSession {
    /// Each exercise done once, in the order first done, as Log lists them, those of a superset of
    /// `workout`, as it is now, together.
    public func items(in list: ExerciseList, of workout: Workout?) -> [FinishedItem] {
        let logged = loggedExercises(in: list)
        let groups = workout?.supersets(in: logged) ?? logged.map { [$0] }
        return groups.flatMap { group in
            group.enumerated().map { index, exercise in
                var item = FinishedItem(exercise)
                item.joinsNext = index + 1 < group.count
                return item
            }
        }
    }
}

extension FinishedItem {
    fileprivate init(_ logged: LoggedExercise) {
        self.init(
            id: .init(row: logged.rounds[0].sides[0].row, exercise: logged.id),
            name: logged.name,
            logged: logged,
            joinsNext: false,
        )
    }
}
