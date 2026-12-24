import Foundation

// How the screen after a workout reads.

extension WorkoutSession {
    /// How long it took, as large figures, each a number and its unit: "42" "min", "1" "hr" "5"
    /// "min", and under a minute "48" "sec". Rounded to the minute as Log's own length is
    /// (`logLine(sets:locale:calendar:)`), so the two never read a minute apart.
    public func lengthFigures(locale: Locale = .current) -> [(number: String, unit: String)] {
        let seconds = Int(elapsed(at: endedAt ?? startedAt).components.seconds)
        guard seconds >= 60 else { return [(seconds.localized(locale), "sec")] }
        let (hours, minutes) = Int((Double(seconds) / 60).rounded(.toNearestOrEven))
            .quotientAndRemainder(dividingBy: 60)
        let inHours = hours > 0 ? [(number: hours.localized(locale), unit: "hr")] : []
        let inMinutes = hours == 0 || minutes > 0
            ? [(number: minutes.localized(locale), unit: "min")] : []
        return inHours + inMinutes
    }

    /// The time of day it was started and finished, "6:12 AM" and "6:54 AM".
    public func timesOfDay(
        locale: Locale = .current,
        calendar: Calendar = .current,
    ) -> (start: String, finish: String) {
        let style = dateStyle(locale: locale, calendar: calendar).hour().minute()
        return (startedAt.formatted(style), (endedAt ?? startedAt).formatted(style))
    }

    /// "42 minutes", for VoiceOver.
    public func spokenLength(locale: Locale = .current) -> String {
        let length = elapsed(at: endedAt ?? startedAt)
        let units: Set<Duration.UnitsFormatStyle.Unit> = length < .seconds(60)
            ? [.seconds] : [.hours, .minutes]
        return length.formatted(.units(allowed: units, width: .wide).locale(locale))
    }
}

extension FinishedWorkout {
    /// What was done, its numbers apart from its words so they can be drawn as done: "5"
    /// " exercises, " "16" " sets", and, with nothing different from the plan, ", all as planned".
    public func doneText(locale: Locale = .current) -> [(text: String, isNumber: Bool)] {
        let exercises = Set(workoutSession.sets.map(\.exerciseID)).count
        let sets = workoutSession.setsDone
        // Its sets too: a plan edited mid-workout to what was done differs in nothing now, while
        // the sets before the edit still show over or under theirs.
        let isAsPlanned = differences(locale: locale).isEmpty && notDone.isEmpty
            && !doneSets.contains { $0.isMore || $0.isLess }
        return [
            (exercises.localized(locale), true),
            (exercises == 1 ? " exercise, " : " exercises, ", false),
            (sets.localized(locale), true),
            ((sets == 1 ? " set" : " sets") + (isAsPlanned ? ", all as planned" : ""), false),
        ]
    }

    /// "Not done: Face pull, Plank"; nil with every exercise done.
    public func notDoneText(locale: Locale = .current) -> String? {
        let names = notDone
        guard !names.isEmpty else { return nil }
        return "Not done: " + names.formatted(.list(type: .and, width: .narrow).locale(locale))
    }
}

extension FinishedWorkout {
    /// "42 minutes. Heart rate: average 124, highest 161.", for VoiceOver.
    public func spokenLength(locale: Locale = .current) -> String {
        let length = workoutSession.spokenLength(locale: locale)
        guard let line = heartRateLine else { return length }
        let (average, highest) = (line.average.localized(locale), line.highest.localized(locale))
        return "\(length). Heart rate: average \(average), highest \(highest)."
    }

    /// What the line of time shows, for VoiceOver: "16 sets, 3 over plan, 2 under plan".
    public func spokenTimeline(locale: Locale = .current) -> String {
        let sets = doneSets
        let ways = [
            (sets.count(where: \.isMore), "over plan"),
            (sets.count(where: \.isLess), "under plan"),
        ]
        let differing = ways.filter { $0.0 > 0 }.map { "\($0.0.localized(locale)) \($0.1)" }
        return ([counted(sets.count, "set", "sets", locale: locale)] + differing)
            .joined(separator: ", ")
    }
}
