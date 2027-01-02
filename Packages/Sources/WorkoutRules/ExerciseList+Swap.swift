extension ExerciseList {
    /// The filters a list opens with to show the exercises like `exercises`, the one a swap
    /// replaces or those in a progression: their muscle groups (`groups(of:)`) and the kind most
    /// of them are; with no groups, the kind alone, and with no exercises, none.
    public func filter(openingFor exercises: [Exercise]) -> ExerciseFilter {
        guard !exercises.isEmpty else { return ExerciseFilter() }
        return ExerciseFilter(
            muscleGroups: exercises.reduce(into: []) { $0.formUnion(groups(of: $1)) },
            kind: exercises.kind,
        )
    }

    /// The view Swap exercise opens on for `exercise`: its progressions, or all exercises for one
    /// in none, whose progressions' view has nothing to swap to.
    public func swapView(openingFor exercise: Exercise) -> SwapView {
        progressions(with: exercise.id).isEmpty ? .all : .progression
    }

    /// `exercise`'s muscle groups; one with none set has those of the built-in its name holds.
    func groups(of exercise: Exercise) -> Set<MuscleGroup> {
        exercise.muscleGroups.isEmpty
            ? namesake(of: exercise)?.muscleGroups ?? [] : exercise.muscleGroups
    }

    /// What the list shows with `query` typed once its filters change
    /// (`ExerciseFilter.keeping(_:from:)`). In place of `current`, with `view` the view picked
    /// until then: its progressions' rows, if they are what shows and Level alone changed, since
    /// any other filter takes the list to All exercises. Else the filters' matches. `current` is
    /// nil but in a swap, and `opened` is as `filtered(by:matching:opened:)` has it.
    public func listed(
        after change: (filter: ExerciseFilter, isLevelAlone: Bool),
        matching query: String,
        swapping current: Exercise?,
        in view: SwapView,
        opened: Set<Exercise.ID>?,
    ) -> [Exercise] {
        if let current, change.isLevelAlone, view.shown(matching: query) == .progression {
            return progressions(with: current.id).flatMap { shown(of: $0, by: change.filter) }
        }
        return filtered(
            by: change.filter,
            matching: query,
            opened: change.isLevelAlone ? opened : nil,
        ).matches
    }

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

/// The two views of Swap exercise's list.
public enum SwapView: Hashable, Sendable {
    /// The progressions the one swapped is in (`ExerciseList.progressions(with:)`).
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

    /// The filter as it narrows the list. A list can open with filters nobody chose, as Swap
    /// exercise's does (`ExerciseList.filter(openingFor:)`), and while it `isAsOpened`, until
    /// someone changes them, a search looks past them: an exercise outside them would look
    /// missing, with no Create for a name one has. Level, which someone did choose, holds
    /// through it.
    public func inForce(isAsOpened: Bool, matching query: String) -> Self {
        isAsOpened && !ExerciseList.createdName(from: query).isEmpty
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
