import Foundation

// How a muscle group's own screen reads, and what VoiceOver reads for it.

extension MuscleGroup {
    /// "Core workouts", "Leg workouts".
    public var workoutsTitle: String {
        switch self {
        case .arms: "Arm workouts"
        case .back: "Back workouts"
        case .chest: "Chest workouts"
        case .core: "Core workouts"
        case .legs: "Leg workouts"
        case .shoulders: "Shoulder workouts"
        }
    }
}

extension GroupRecency {
    /// "3 sets · Last trained 16 days ago", "0 sets · Not trained yet".
    public func summaryText(locale: Locale = .current) -> String {
        "\(counted(sets, "set", "sets", locale: locale)) · \(lastTrainedText(locale: locale))"
    }
}

extension LoggedExercise {
    /// "3 sets", a round done one side at a time counted once.
    public func setsText(locale: Locale = .current) -> String {
        counted(rounds.count, "set", "sets", locale: locale)
    }
}

extension GroupWorkout {
    /// "Leg day, Tuesday, December 22. Goblet squat, 3 sets. Calf raise, 1 set", under `name`.
    public func spokenText(
        name: String,
        locale: Locale = .current,
        calendar: Calendar = .current,
    ) -> String {
        let day = workoutSession.startedAt.formatted(
            dateStyle(locale: locale, calendar: calendar).weekday(.wide).month(.wide).day(),
        )
        let done = exercises.map { "\($0.name), \($0.setsText(locale: locale))" }
        return (["\(name), \(day)"] + done).joined(separator: ". ")
    }
}
