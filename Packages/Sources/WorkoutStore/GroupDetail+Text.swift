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
