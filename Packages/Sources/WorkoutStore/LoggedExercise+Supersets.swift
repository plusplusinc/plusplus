import Foundation

extension Workout {
    /// `exercises`, in the order a workout session first did them, with those of one of this
    /// workout's supersets together. As it is now it may join two that a workout done earlier did
    /// one after the other, so only those done in turns are.
    public func supersets(in exercises: [LoggedExercise]) -> [[LoggedExercise]] {
        exercises.reduce(into: []) { groups, exercise in
            if let last = groups.last?.last, goesOn(from: last, to: exercise) {
                groups[groups.count - 1].append(exercise)
            } else {
                groups.append([exercise])
            }
        }
    }

    private func goesOn(from one: LoggedExercise, to next: LoggedExercise) -> Bool {
        guard !supersets(of: one).isDisjoint(with: supersets(of: next)) else { return false }
        // With one set of the first there is no turn to wait for.
        guard one.rounds.count > 1, let start = next.rounds.first?.sides.first else { return true }
        return one.rounds[1].sides.allSatisfy { $0.loggedAt >= start.loggedAt }
    }

    private func supersets(of exercise: LoggedExercise) -> Set<UUID> {
        let rows = Set(exercise.rounds.flatMap(\.sides).map(\.row))
        return Set(exercises.filter { rows.contains($0.id) }.compactMap(\.supersetID))
    }
}
