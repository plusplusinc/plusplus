extension ExerciseList {
    /// The filters Swap exercise's list opens with, which show the exercises like `exercise`: its
    /// muscle groups and its kind. One with no groups set has those of the built-in its name
    /// holds; with none there either, its kind alone.
    public func swapFilter(for exercise: Exercise) -> ExerciseFilter {
        let groups = exercise.muscleGroups.isEmpty
            ? namesake(of: exercise)?.muscleGroups ?? [] : exercise.muscleGroups
        return ExerciseFilter(muscleGroups: groups, kind: exercise.kind)
    }

    /// The exercise with muscles known, of the same kind, that the name of one with none holds,
    /// the longest such name winning: Incline push-up over Push-up. Not a name of a letter or
    /// two, which most names would hold.
    private func namesake(of exercise: Exercise) -> Exercise? {
        guard exercise.tags.primary.isEmpty else { return nil }
        let name = FilterOffer.folded(exercise.name)
        return all
            .filter { other in
                let otherName = FilterOffer.folded(other.name)
                return !other.tags.primary.isEmpty && other.kind == exercise.kind
                    && otherName.count > 2 && name.contains(otherName)
            }
            .max { $0.name.count < $1.name.count }
    }

    /// What Swap exercise's list shows, for `current`'s place: as `filtered(by:matching:)`, but
    /// for two things. With nothing typed, `current` is left out. Once something is typed, the
    /// filters the list opened with narrow nothing: nobody chose them, and an exercise outside
    /// them would look missing, with no Create for a name one has. Any other filters do.
    public func filtered(
        by filter: ExerciseFilter,
        matching query: String,
        swapping current: Exercise,
    ) -> FilteredExercises {
        guard !Self.createdName(from: query).isEmpty else {
            return filtered(by: filter, matching: query, besides: current.id)
        }
        let isAsOpened = filter == swapFilter(for: current)
        return filtered(by: isAsOpened ? ExerciseFilter() : filter, matching: query)
    }
}
