import Foundation

// How an exercise a finished workout did reads in the workout's list.

extension LoggedExercise {
    var load: Load? {
        exercise?.load
    }

    private var qualifier: SetsQualifier {
        SetsQualifier(isPerSide: isPerSide, load: load)
    }

    /// What was done, as a row reads its plan (`[SetNumbers].lineParts`): "3 × 5 reps" and
    /// "55 lb", "6, 5, 4 reps", "3 × 45s per side", a set done a side at a time as its lesser side;
    /// in
    /// parts, for the row to join.
    public func doneParts(locale: Locale = .current) -> [String] {
        isAlike
            ? rounds.map(\.counted.numbers).lineParts(qualifier, locale: locale)
            : rounds.map { $0.figure(load: load, locale: locale) }
    }

    /// Whether its sets are all in one measure, and all with a weight or all without, as sets
    /// are but where the exercise was customized between them: others can't share a line's unit.
    private var isAlike: Bool {
        let numbers = rounds.map(\.counted.numbers)
        return Set(numbers.map(\.target.measure)).count == 1
            && Set(numbers.map { $0.weight == nil }).count == 1
    }

    /// Its row for VoiceOver: "Dumbbell row. Up 5 pounds. 3 sets of 10 reps per side, 25
    /// pounds"; the change left out for nil.
    public func spoken(change: Change?, locale: Locale = .current) -> String {
        let done = isAlike
            ? rounds.map(\.counted.numbers).spokenLine(qualifier, locale: locale)
            : rounds.map { $0.spokenFigure(load: load, locale: locale) }.joined(separator: ", ")
        return [
            name,
            change?.spokenText(locale: locale),
            done,
        ]
        .compactMap(\.self)
        .joined(separator: ". ")
    }
}
