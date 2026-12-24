import Foundation

// How an exercise a finished workout did reads in the workout's list.

/// Where an exercise's sets differed from their plan: what the plan asked for, and which way or
/// ways they went.
public struct OffPlan: Equatable, Sendable {
    /// "Planned 6 reps", "Planned 45 lb", or both, "Planned 6 reps · 45 lb": only what differed.
    public let text: String
    public let isMore: Bool
    public let isLess: Bool
    /// "Planned 6 reps, 45 pounds, over plan".
    let spoken: String
}

extension LoggedExercise {
    var load: Load? {
        exercise?.load
    }

    private var qualifier: SetsQualifier {
        SetsQualifier(isPerSide: isPerSide, load: load)
    }

    /// What was done, as a row reads its plan (`[SetNumbers].lineParts`): "3 × 5 reps · 55 lb",
    /// "6, 5, 4 reps", "3 × 45s per side", a set done a side at a time as its lesser side.
    public func doneText(locale: Locale = .current) -> String {
        guard isAlike else {
            return rounds.map { $0.figure(load: load, locale: locale) }
                .joined(separator: " · ")
        }
        return rounds.map(\.counted.numbers).lineParts(qualifier, locale: locale)
            .joined(separator: " · ")
    }

    /// Whether its sets are all in one measure, and all with a weight or all without, as sets
    /// are but where the exercise was customized between them: others can't share a line's unit.
    private var isAlike: Bool {
        let numbers = rounds.map(\.counted.numbers)
        return Set(numbers.map(\.target.measure)).count == 1
            && Set(numbers.map { $0.weight == nil }).count == 1
    }

    /// Where its sets differed from their plan; nil with every one as planned.
    public func offPlan(locale: Locale = .current) -> OffPlan? {
        let ways = rounds.reduce(into: Set<AgainstPlan>()) { $0.formUnion($1.ways) }
        guard !ways.isEmpty else { return nil }
        let planned = rounds.map(\.planned)
        let differs = rounds.flatMap(\.kept).map { $0.numbers.against($0.plannedNumbers) }
        let shows = (
            target: differs.contains { $0.target != .same },
            weight: differs.contains { $0.weight != .same },
        )
        let line = planned.lineParts(qualifier, counted: false, locale: locale)
        let texts = (shows.target ? Array(line.prefix(1)) : [])
            + (shows.weight ? Array(line.dropFirst()) : [])
        let spoken = (shows.target ? [planned.spokenText(of: .target, locale: locale)] : [])
            + (shows.weight ? [planned.spokenText(of: .weight, locale: locale)] : [])
        let way = ways.count > 1 ? "over and under plan"
            : ways.contains(.more) ? "over plan" : "under plan"
        return OffPlan(
            text: "Planned " + texts.joined(separator: " · "),
            isMore: ways.contains(.more),
            isLess: ways.contains(.less),
            spoken: "Planned \((spoken + [way]).joined(separator: ", "))",
        )
    }

    /// Its row for VoiceOver: "Dumbbell row. Up 5 pounds. 3 sets of 10 reps per side, 25
    /// pounds", and with `showsPlan` and sets off it, ". Planned 20 pounds, over plan"; the
    /// change left out for nil.
    public func spoken(
        change: Change?,
        showsPlan: Bool,
        locale: Locale = .current,
    ) -> String {
        let done = isAlike
            ? rounds.map(\.counted.numbers).spokenLine(qualifier, locale: locale)
            : rounds.map { $0.spokenFigure(load: load, locale: locale) }.joined(separator: ", ")
        return [
            name,
            change?.spokenText(locale: locale),
            done,
            showsPlan ? offPlan(locale: locale)?.spoken : nil,
        ]
        .compactMap(\.self)
        .joined(separator: ". ")
    }
}
