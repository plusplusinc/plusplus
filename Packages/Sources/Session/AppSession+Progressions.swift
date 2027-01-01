import WorkoutStore

extension AppSession {
    /// Makes `edit` at once. No workout is read again: a progression changes no row. An exercise's
    /// own change under way keeps it, being made to the list as it is once stored
    /// (`changeExercises(weightUnit:storing:listing:)`).
    public func change(_ edit: ProgressionEdit) {
        exercises = exercises.making(edit)
    }
}
