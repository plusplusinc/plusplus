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

    /// What the exercise `id` asks for next time where that isn't its plan's, naming only what
    /// changed: "6 reps · 70 lb"; nil where nothing did. One in the workout twice has each row's.
    public func nextText(of id: Exercise.ID, locale: Locale = .current) -> NextText? {
        let next = next
        let changes = rowsToSet(of: id).compactMap { id -> NextText? in
            guard let before = workout.exercises.first(where: { $0.id == id }),
                  let after = next.exercises.first(where: { $0.id == id })
            else { return nil }
            return after.changes(
                since: before,
                countingSetsAs: !workout.speaksForRounds(before) ? nil
                    : workout.goesInRounds(id) ? "round" : "set",
                locale: locale,
            )
        }
        guard !changes.isEmpty else { return nil }
        return NextText(
            text: changes.map(\.text).joined(separator: ", "),
            spoken: changes.map(\.spoken).joined(separator: ", "),
        )
    }
}

/// Next time's changed numbers in a line, and as VoiceOver says them: "70 lb", "70 pounds".
public struct NextText: Equatable, Sendable {
    public let text: String
    public let spoken: String
}

extension WorkoutExercise {
    /// The numbers of its plan that aren't those of `before`, the same row earlier; its sets,
    /// called a `countingSetsAs`, left out for nil.
    fileprivate func changes(
        since before: WorkoutExercise,
        countingSetsAs word: String?,
        locale: Locale,
    ) -> NextText? {
        let rounds = rounds.map {
            (now: plannedNumbers(round: $0), then: before.plannedNumbers(round: $0))
        }
        var parts: [NextText] = []
        if let word, plan.sets != before.plan.sets {
            let sets = counted(plan.sets, word, word + "s", locale: locale)
            parts.append(.init(text: sets.replacing(" ", with: noBreakSpace), spoken: sets))
        }
        let line = numberParts(locale: locale)
        if rounds.contains(where: { !$0.now.target.isSame(as: $0.then.target) }) {
            parts += line.prefix(1)
        }
        if rounds.contains(where: { !$0.now.hasSameWeight(as: $0.then) }) {
            parts += line.dropFirst()
        }
        guard !parts.isEmpty else { return nil }
        return NextText(
            text: parts.map(\.text).joined(separator: " · "),
            spoken: parts.map(\.spoken).joined(separator: ", "),
        )
    }
}
