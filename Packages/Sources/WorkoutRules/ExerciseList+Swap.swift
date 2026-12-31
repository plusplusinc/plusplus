extension ExerciseList {
    /// The filters Swap exercise's list opens with, which show the exercises like `exercise`: its
    /// muscle groups and its kind. One with no groups set has those of the built-in its name
    /// holds; with none there either, its kind alone.
    public func swapFilter(for exercise: Exercise) -> ExerciseFilter {
        let groups = exercise.muscleGroups.isEmpty
            ? namesake(of: exercise)?.muscleGroups ?? [] : exercise.muscleGroups
        return ExerciseFilter(muscleGroups: groups, kind: exercise.kind)
    }

    /// The progression `exercise` is in, easiest first, itself among them; empty where there is
    /// none. A created one is in that of the built-in its name holds, right after it: Push-up,
    /// Depth pushup, Decline push-up. A built-in's is by its id, so a customized one keeps its own.
    ///
    /// Difficulty is its one filter, and leaves it in its own order.
    public func progression(
        with exercise: Exercise,
        by filter: ExerciseFilter = ExerciseFilter(),
    ) -> [Exercise] {
        let whole = wholeProgression(with: exercise)
        return filter.isDifficultyOn ? whole.filter { passesDifficulty($0, in: filter) } : whole
    }

    private func wholeProgression(with exercise: Exercise) -> [Exercise] {
        if let own = Self.progression(of: exercise.id) {
            return own.compactMap(self.exercise(id:))
        }
        guard let namesake = namesake(of: exercise), let its = Self.progression(of: namesake.id)
        else { return [] }
        return its.compactMap(self.exercise(id:))
            .flatMap { $0.id == namesake.id ? [$0, exercise] : [$0] }
    }

    private static func progression(of id: Exercise.ID) -> [Exercise.ID]? {
        progressions.first { $0.contains(id) }
    }

    /// Built-ins that work up to one another, each from the easiest to the hardest, by id.
    static let progressions: [[Exercise.ID]] = [
        ["incline-push-up", "push-up", "decline-push-up", "ring-push-up"],
        ["inverted-row", "chin-up", "pull-up"],
        ["bodyweight-squat", "goblet-squat", "barbell-back-squat"],
        ["reverse-lunge", "walking-lunge-alternating", "bulgarian-split-squat"],
    ]

    /// The exercise with muscles known, of the same kind, that the name of one with none holds,
    /// the longest such name winning: Incline push-up over Push-up. Not a name of a letter or
    /// two, which most names would hold.
    func namesake(of exercise: Exercise) -> Exercise? {
        guard exercise.tags.primary.isEmpty else { return nil }
        let name = FilterOffer.folded(exercise.name)
        return all
            .filter { other in
                guard !other.tags.primary.isEmpty, other.kind == exercise.kind else { return false }
                let otherName = FilterOffer.folded(other.name)
                return otherName.count > 2 && name.contains(otherName)
            }
            .max { $0.name.count < $1.name.count }
    }
}

extension ExerciseFilter {
    /// The filter as it narrows the list. Swap exercise's opens with filters nobody chose
    /// (`ExerciseList.swapFilter(for:)`), and until someone changes them, while they are still
    /// those opened for `current`, a search looks past them: an exercise outside them would look
    /// missing, with no Create for a name one has. Nil in Add exercise, and once changed.
    /// Difficulty, which someone did choose, holds through it.
    public func inForce(openedFor current: Exercise.ID?, matching query: String) -> Self {
        current != nil && !ExerciseList.createdName(from: query).isEmpty
            ? Self(difficulty: difficulty) : self
    }
}
