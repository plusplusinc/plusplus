import Foundation

// How the screen after a workout reads.

extension WorkoutSession {
    /// How long it took, as a large figure and what it counts: "42" "minutes", "1:05" "hours",
    /// and under a minute "48" "seconds". Rounded to the minute as Log's own length is
    /// (`logLine(locale:calendar:)`), so the two never read a minute apart.
    public func lengthFigure(locale: Locale = .current) -> (number: String, unit: String) {
        let seconds = Int(elapsed(at: endedAt ?? startedAt).components.seconds)
        guard seconds >= 60 else {
            return (seconds.localized(locale), seconds == 1 ? "second" : "seconds")
        }
        let minutes = Int((Double(seconds) / 60).rounded(.toNearestOrEven))
        guard minutes >= 60 else {
            return (minutes.localized(locale), minutes == 1 ? "minute" : "minutes")
        }
        let length = Duration.seconds(minutes * 60)
        return (length.formatted(.time(pattern: .hourMinute).locale(locale)), "hours")
    }

    /// "42 minutes", for VoiceOver.
    public func spokenLength(locale: Locale = .current) -> String {
        let length = elapsed(at: endedAt ?? startedAt)
        let units: Set<Duration.UnitsFormatStyle.Unit> = length < .seconds(60)
            ? [.seconds] : [.hours, .minutes]
        return length.formatted(.units(allowed: units, width: .wide).locale(locale))
    }

    /// The large figures in a sentence, for VoiceOver: "42 minutes, 9 sets", and with a heart
    /// rate, ", average heart rate 132".
    public func spokenFigures(averageBeats: Int?, locale: Locale = .current) -> String {
        let sets = counted(setsDone, "set", "sets", locale: locale)
        let heart = averageBeats.map { ", average heart rate \($0.localized(locale))" } ?? ""
        return "\(spokenLength(locale: locale)), \(sets)\(heart)"
    }

    /// "3 exercises", over the list of them.
    public func exercisesText(locale: Locale = .current) -> String {
        counted(Set(sets.map(\.exerciseID)).count, "exercise", "exercises", locale: locale)
    }
}

extension FinishedWorkout {
    /// Whether every set of the workout was done, each at its plan's numbers.
    public var isAsPlanned: Bool {
        // The sets too: a plan edited mid-workout to what was done differs in nothing now, while
        // the sets before the edit still show over or under theirs.
        differences().isEmpty && notDone.isEmpty
            && workoutSession.sets.allSatisfy { $0.againstPlan.allSatisfy { $0 == .same } }
    }

    /// "Not done: Face pull, Plank"; nil with every exercise done.
    public func notDoneText(locale: Locale = .current) -> String? {
        let names = notDone
        guard !names.isEmpty else { return nil }
        return "Not done: " + names.formatted(.list(type: .and, width: .narrow).locale(locale))
    }
}
