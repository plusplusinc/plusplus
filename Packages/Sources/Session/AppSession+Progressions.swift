import WorkoutStore

extension AppSession {
    /// Makes `edit` at once, and sends the store all that is changed of the progressions; one it
    /// refuses is made again (`StoreWrites`). No workout is read again: a progression changes no
    /// row. An exercise's own change under way keeps it, being made to the list as it is once
    /// stored (`changeExercises(weightUnit:storing:listing:)`). An exercise `edit` names is stored
    /// first: await `create(_:)` before this.
    public func change(_ edit: ProgressionEdit) {
        let before = exercises.progressionChanges
        exercises = exercises.making(edit)
        let changes = exercises.progressionChanges
        guard changes != before else { return }
        writes.send(.progressions(changes))
    }
}
