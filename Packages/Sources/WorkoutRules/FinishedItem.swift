import Foundation

/// A row of a finished workout's list: an exercise, and what was done of it.
public struct FinishedItem: Identifiable, Equatable, Sendable {
    /// The row it was done in, and the exercise, as a row can have changed to another midway. One
    /// the workout has since lost, its exercise in another, is that one's: two logs of a workout
    /// then share a row, so one page can turn into the other.
    public struct Key: Hashable, Sendable {
        public let row: WorkoutExercise.ID
        public let exercise: Exercise.ID
        /// The section of one that would share another's row and exercise: one done in two
        /// sections, its row then taken out of the workout.
        public let section: WorkoutSection.ID?

        init(row: WorkoutExercise.ID, exercise: Exercise.ID, section: WorkoutSection.ID? = nil) {
            self.row = row
            self.exercise = exercise
            self.section = section
        }
    }

    public let id: Key
    public let name: String
    public let logged: LoggedExercise
    /// Whether it is in a superset with the one after it.
    public internal(set) var joinsNext: Bool
    /// The section it was done in, as it was that day; nil in a workout that had none.
    public let section: WorkoutSection?
}

extension WorkoutSession {
    /// Each exercise done once, in the order first done, as Log lists them, those of a superset of
    /// `workout`, as it is now, together. With sections, those of each are together, the sections
    /// in the order first done, and an exercise done in two is in both.
    public func items(in list: ExerciseList, of workout: Workout?) -> [FinishedItem] {
        let rows = workout?.exercises ?? []
        // The rows still there are their own exercises', before any stands in for one gone.
        var taken = Set(
            sets.filter { set in rows.contains { $0.id == set.row } }
                .map { FinishedItem.Key(row: $0.row, exercise: $0.exerciseID) },
        )
        var given: Set<FinishedItem.Key> = []
        return inSections.flatMap { part in
            let logged = part.session.loggedExercises(in: list)
            let groups = workout?.supersets(in: logged) ?? logged.map { [$0] }
            return groups.flatMap { group in
                group.enumerated().map { index, exercise in
                    let key = exercise.key(among: rows, taken: &taken)
                    let isNew = given.insert(key).inserted
                    return FinishedItem(
                        id: isNew ? key : FinishedItem.Key(
                            row: key.row, exercise: key.exercise, section: part.section?.id,
                        ),
                        name: exercise.name,
                        logged: exercise,
                        joinsNext: index + 1 < group.count,
                        section: part.section,
                    )
                }
            }
        }
    }
}

extension [FinishedItem] {
    /// The sections they were done in, in the order first done; none in a workout without any.
    public var sections: [WorkoutSection] {
        reduce(into: []) { sections, item in
            if let section = item.section, sections.last?.id != section.id {
                sections.append(section)
            }
        }
    }
}

extension LoggedExercise {
    /// Its row, where `rows` still has it, or the first of its exercise there not `taken`.
    fileprivate func key(
        among rows: [WorkoutExercise],
        taken: inout Set<FinishedItem.Key>,
    ) -> FinishedItem.Key {
        let done = FinishedItem.Key(row: rounds[0].sides[0].row, exercise: id)
        guard !taken.contains(done) else { return done }
        let moved = rows.lazy.filter { $0.exercise.id == id }
            .map { FinishedItem.Key(row: $0.id, exercise: id) }
            .first { !taken.contains($0) }
        let key = moved ?? done
        taken.insert(key)
        return key
    }
}
