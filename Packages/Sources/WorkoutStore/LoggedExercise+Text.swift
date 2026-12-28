import Foundation

// How an exercise a finished workout did reads in the workout's list.

extension LoggedExercise {
    var load: Load? {
        exercise?.load
    }

    private var qualifier: SetsQualifier {
        SetsQualifier(isPerSide: isPerSide, load: load)
    }

    /// What was done, as a row reads its plan (`[SetNumbers].lineParts`): "3 × 5 reps · 55 lb",
    /// "6, 5, 4 reps", "3 × 45s per side", a set done a side at a time as its lesser side; in
    /// parts, for the row to join. With fewer sets than `plannedSets` it says so first: "1 of 3
    /// sets", "10 reps".
    public func doneParts(plannedSets: Int? = nil, locale: Locale = .current) -> [String] {
        let short = plannedSets.map {
            "\(rounds.count.localized(locale)) of \(counted($0, "set", "sets", locale: locale))"
                .replacing(" ", with: noBreakSpace)
        }
        let done = isAlike
            ? rounds.map(\.counted.numbers)
            .lineParts(qualifier, counted: short == nil, locale: locale)
            : rounds.map { $0.figure(load: load, locale: locale) }
        return (short.map { [$0] } ?? []) + done
    }

    /// Whether its sets are all in one measure, and all with a weight or all without, as sets
    /// are but where the exercise was customized between them: others can't share a line's unit.
    private var isAlike: Bool {
        let numbers = rounds.map(\.counted.numbers)
        return Set(numbers.map(\.target.measure)).count == 1
            && Set(numbers.map { $0.weight == nil }).count == 1
    }

    /// What its plan asked for where its sets differed from it, for VoiceOver: "Planned 6 reps, 45
    /// pounds, over plan"; nil with every one as planned.
    func offPlan(locale: Locale = .current) -> String? {
        let ways = rounds.reduce(into: Set<AgainstPlan>()) { $0.formUnion($1.ways) }
        guard !ways.isEmpty else { return nil }
        let planned = rounds.map(\.planned)
        let differs = rounds.flatMap(\.kept).map { $0.numbers.against($0.plannedNumbers) }
        let shows = (
            target: differs.contains { $0.target != .same },
            weight: differs.contains { $0.weight != .same },
        )
        let spoken = (shows.target ? [planned.spokenText(of: .target, locale: locale)] : [])
            + (shows.weight ? [planned.spokenText(of: .weight, locale: locale)] : [])
        let way = ways.count > 1 ? "over and under plan"
            : ways.contains(.more) ? "over plan" : "under plan"
        return "Planned \((spoken + [way]).joined(separator: ", "))"
    }

    /// Its row for VoiceOver: "Dumbbell row. Up 5 pounds. 3 sets of 10 reps per side, 25
    /// pounds", and with `showsPlan` and sets off it, ". Planned 20 pounds, over plan"; the
    /// change left out for nil. With fewer sets than `plannedSets` it says that too, "Planned 3
    /// sets".
    public func spoken(
        change: Change?,
        showsPlan: Bool,
        plannedSets: Int? = nil,
        locale: Locale = .current,
    ) -> String {
        let done = isAlike
            ? rounds.map(\.counted.numbers).spokenLine(qualifier, locale: locale)
            : rounds.map { $0.spokenFigure(load: load, locale: locale) }.joined(separator: ", ")
        return [
            name,
            change?.spokenText(locale: locale),
            done,
            showsPlan ? plannedSets.map {
                "Planned " + counted($0, "set", "sets", locale: locale)
            } : nil,
            showsPlan ? offPlan(locale: locale) : nil,
        ]
        .compactMap(\.self)
        .joined(separator: ". ")
    }
}
