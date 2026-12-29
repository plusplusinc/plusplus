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
    /// What was done, or nil for an exercise with no set done.
    public let logged: LoggedExercise?
    /// How many sets the plan asked for, where fewer were done; else nil.
    public let setsPlanned: Int?
    /// Whether it is in a superset with the one after it.
    public internal(set) var joinsNext: Bool

    /// How it went against its plan: over or under it, fewer sets than it asked for included; nil
    /// as planned.
    public var standing: AgainstPlan? {
        logged?.planNote()?.against ?? (setsPlanned == nil ? nil : .less)
    }
}

extension FinishedWorkout {
    /// The workout's rows in its order, each with what was done in it, then any exercise done in a
    /// row since taken out or changed to another.
    public func items(in list: ExerciseList) -> [FinishedItem] {
        let joined = workout.joinedToNext
        let rows = workout.exercises.map { row in
            let logged = logged(in: list) { $0.row == row.id && $0.exerciseID == row.exercise.id }
                .first
            return FinishedItem(
                id: .init(row: row.id, exercise: row.exercise.id),
                name: row.exercise.name,
                logged: logged,
                setsPlanned: logged.flatMap { $0.rounds.count < row.plan.sets ? row.plan.sets : nil
                },
                joinsNext: joined.contains(row.id),
            )
        }
        let ids = Set(rows.map(\.id))
        return rows +
            logged(in: list) { !ids.contains(.init(row: $0.row, exercise: $0.exerciseID)) }
            .map(FinishedItem.init)
    }

    private func logged(
        in list: ExerciseList,
        where isIncluded: (LoggedSet) -> Bool,
    ) -> [LoggedExercise] {
        var part = workoutSession
        part.sets = part.sets.filter(isIncluded)
        return part.loggedExercises(in: list)
    }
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
            setsPlanned: nil,
            joinsNext: false,
        )
    }
}
