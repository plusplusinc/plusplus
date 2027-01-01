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
    /// Level is its one filter, and leaves it in its own order.
    public func progression(
        with exercise: Exercise,
        by filter: ExerciseFilter = ExerciseFilter(),
    ) -> [Exercise] {
        wholeProgression(with: exercise).filter { passesLevel($0, in: filter) }
    }

    /// What the list shows with `query` typed once its filters change
    /// (`ExerciseFilter.keeping(_:from:)`). In place of `current`, with `view` the view picked
    /// until then: its progression, if that is what shows and Level alone changed, since any other
    /// filter takes the list to All exercises. Else the filters' matches. `current` is nil in Add
    /// exercise, and `opened` is it while the filters are those the list opened with.
    public func listed(
        after change: (filter: ExerciseFilter, isLevelAlone: Bool),
        matching query: String,
        swapping current: Exercise?,
        in view: SwapView,
        openedFor opened: Exercise.ID?,
    ) -> [Exercise] {
        if let current, change.isLevelAlone, view.shown(matching: query) == .progression,
           hasProgression(current)
        {
            return progression(with: current, by: change.filter)
        }
        return filtered(
            by: change.filter,
            matching: query,
            openedFor: change.isLevelAlone ? opened : nil,
        ).matches
    }

    /// Whether `exercise` is in a progression.
    public func hasProgression(_ exercise: Exercise) -> Bool {
        !wholeProgression(with: exercise).isEmpty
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
    /// two, which most names would hold. A pass over many exercises hands it `namesakes`, worked
    /// out once.
    func namesake(of exercise: Exercise, among namesakes: [Namesake]? = nil) -> Exercise? {
        guard exercise.tags.primary.isEmpty else { return nil }
        let name = FilterOffer.folded(exercise.name)
        return (namesakes ?? self.namesakes)
            .filter { $0.exercise.kind == exercise.kind && name.contains($0.name) }
            .map(\.exercise)
            .max { $0.name.count < $1.name.count }
    }

    /// An exercise another's name can hold, and its name folded to look for in it.
    typealias Namesake = (exercise: Exercise, name: String)

    /// Each of them: folding every name is most of what finding one costs.
    var namesakes: [Namesake] {
        all.lazy.filter { !$0.tags.primary.isEmpty }
            .map { ($0, FilterOffer.folded($0.name)) }
            .filter { $0.1.count > 2 }
    }
}

/// The two views of Swap exercise's list, for an exercise with a progression.
public enum SwapView: Hashable, Sendable {
    /// The exercises that work up to the one swapped and on from it
    /// (`ExerciseList.progression(with:by:)`).
    case progression
    /// The list as Add exercise's, narrowed by filters.
    case all

    /// The view showing with this one picked: typing searches every exercise from either, so while
    /// something is typed it is all exercises, and with the search cleared or closed this one
    /// again.
    public func shown(matching query: String) -> Self {
        ExerciseList.createdName(from: query).isEmpty ? self : .all
    }
}

extension ExerciseFilter {
    /// The filter as the list goes from showing one view to showing another, by a tap on their
    /// control, or by a search starting or ending: Level, which both have, is off in the new
    /// one. Carried into a search, it hid the very exercise typed.
    public func moved(from old: SwapView, to new: SwapView) -> Self {
        guard new != old else { return self }
        var moved = self
        moved.level = Level.scale
        return moved
    }

    /// The filter as it narrows the list. Swap exercise's opens with filters nobody chose
    /// (`ExerciseList.swapFilter(for:)`), and until someone changes them, while they are still
    /// those opened for `current`, a search looks past them: an exercise outside them would look
    /// missing, with no Create for a name one has. Nil in Add exercise, and once changed.
    /// Level, which someone did choose, holds through it.
    public func inForce(openedFor current: Exercise.ID?, matching query: String) -> Self {
        current != nil && !ExerciseList.createdName(from: query).isEmpty
            ? Self(level: level) : self
    }

    /// The filter to keep once someone changes the one in force, `shown`, to `changed`, and
    /// whether the rest are as they were. Level alone changed leaves them so, a search still
    /// looking past those the list opened with; any other is then a filter someone chose, one of
    /// those it opened with included, picked again in a search that was looking past it.
    public func keeping(_ changed: Self, from shown: Self) -> (filter: Self, isLevelAlone: Bool) {
        let isLevelAlone = changed.isSameButLevel(as: shown)
        var kept = isLevelAlone ? self : changed
        kept.level = changed.level
        return (kept, isLevelAlone)
    }
}
