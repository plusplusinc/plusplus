import Foundation

extension Workout {
    /// `exercises`, in the order a workout session first did them, with those of one of this
    /// workout's supersets together. As it is now it may join two that a workout done earlier did
    /// one after the other, so only those done in turns are. An exercise swapped in for a member
    /// partway goes right after the one it took over from, whose turns it went on with.
    public func supersets(in exercises: [LoggedExercise]) -> [[LoggedExercise]] {
        exercises.reduce(into: []) { groups, exercise in
            if let place = placeSwapped(exercise, in: groups) {
                groups[place.group].insert(exercise, at: place.index)
            } else if let last = groups.last?.last, goesOn(from: last, to: exercise) {
                groups[groups.count - 1].append(exercise)
            } else {
                groups.append([exercise])
            }
        }
    }

    /// Where `exercise` goes in a superset already in `groups` with one done in a row it was done
    /// in too, a row in a superset; nil where there is none.
    private func placeSwapped(
        _ exercise: LoggedExercise,
        in groups: [[LoggedExercise]],
    ) -> (group: Int, index: Int)? {
        let rows = Set(exercises.lazy.filter { $0.supersetID != nil }.map(\.id))
            .intersection(exercise.rows)
        guard !rows.isEmpty else { return nil }
        for (group, members) in groups.enumerated() where members.count > 1 {
            if let index = members.lastIndex(where: { !$0.rows.isDisjoint(with: rows) }) {
                return (group, index + 1)
            }
        }
        return nil
    }

    private func goesOn(from one: LoggedExercise, to next: LoggedExercise) -> Bool {
        guard !supersets(of: one).isDisjoint(with: supersets(of: next)) else { return false }
        // With one set of the first there is no turn to wait for.
        guard one.rounds.count > 1, let start = next.rounds.first?.sides.first else { return true }
        return one.rounds[1].sides.allSatisfy { $0.loggedAt >= start.loggedAt }
    }

    private func supersets(of exercise: LoggedExercise) -> Set<UUID> {
        let rows = exercise.rows
        return Set(exercises.filter { rows.contains($0.id) }.compactMap(\.supersetID))
    }
}

extension LoggedExercise {
    /// The rows it was done in.
    fileprivate var rows: Set<WorkoutExercise.ID> {
        Set(rounds.flatMap(\.sides).map(\.row))
    }
}
