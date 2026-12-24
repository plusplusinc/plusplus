import Foundation

// How a muscle group's own screen reads, and what VoiceOver reads for it.

extension MuscleGroup {
    /// "Workouts with core".
    public var workoutsTitle: String {
        "Workouts with \(work)"
    }

    /// "None of your workouts have a shoulder exercise."
    public var noWorkoutsText: String {
        "None of your workouts have \(article) \(singular) exercise."
    }

    /// "Add core to a workout".
    public var addToWorkoutTitle: String {
        "Add \(work) to a workout"
    }

    /// "Create a core workout", "Create an arm workout".
    public var createWorkoutTitle: String {
        "Create \(article) \(singular) workout"
    }

    /// What of it goes in a workout: its name, but for back, since "Add back to a workout" reads
    /// as adding something again.
    private var work: String {
        self == .back ? "back exercises" : name.lowercased()
    }

    /// Its name before a noun, "a shoulder exercise".
    private var singular: String {
        switch self {
        case .shoulders: "shoulder"
        case .arms: "arm"
        case .legs: "leg"
        case .chest, .back, .core: name.lowercased()
        }
    }

    private var article: String {
        self == .arms ? "an" : "a"
    }
}

extension GroupRecency {
    /// "3 sets · Last trained 16 days ago", "0 sets · Not trained yet".
    public func summaryText(locale: Locale = .current) -> String {
        "\(counted(sets, "set", "sets", locale: locale)) · \(lastTrainedText(locale: locale))"
    }
}

extension GroupWeek {
    /// "Dec 6", its first day, or "This week".
    public func labelText(locale: Locale = .current, calendar: Calendar = .current) -> String {
        guard !isThisWeek else { return "This week" }
        return firstDay.formatted(
            dateStyle(locale: locale, calendar: calendar).month(.abbreviated).day(),
        )
    }

    /// "Week of December 6, 3 sets", "This week, 0 sets".
    public func spokenText(locale: Locale = .current, calendar: Calendar = .current) -> String {
        let day = firstDay.formatted(
            dateStyle(locale: locale, calendar: calendar).month(.wide).day(),
        )
        let week = isThisWeek ? "This week" : "Week of \(day)"
        return "\(week), \(counted(sets, "set", "sets", locale: locale))"
    }
}

extension GroupWorkout {
    /// "Plank, Dead bug".
    public func exercisesText(locale: Locale = .current) -> String {
        exercises.map(\.name)
            .formatted(.list(type: .and, width: .narrow).locale(locale))
    }
}
