import Foundation

// How a value reads where its sets differ (`SetValues`): each set's number, or, for more sets
// than a line holds or where a line is short, the lowest and highest.

extension WorkoutExercise {
    /// Up to this many sets read one by one, "12, 10, 8"; more read as their range, "6–12".
    private static let mostListed = 5

    /// Whether its sets are few enough to read one by one.
    var isListed: Bool {
        plan.sets <= Self.mostListed
    }

    /// A part's number for each set, the first first, where it is Variable and they differ; nil
    /// where every set is alike, which reads as one number.
    func variedAmounts(of part: PlanPart) -> [Double]? {
        guard isVariable(part) else { return nil }
        let amounts = rounds.map { at(round: $0).amount(of: part) }
        return amounts.allSatisfy { $0 == amounts.first } ? nil : amounts
    }

    /// The sets that differ as one value: "12, 10, 8", "30, 35, 40 lb", "30s, 45s, 1m"; as a
    /// range for more than `mostListed` of them or with `isRange`, "8–12", "30–40 lb"; nil where
    /// every set is alike.
    func variedText(of part: PlanPart, isRange: Bool = false, locale: Locale) -> String? {
        guard let amounts = variedAmounts(of: part) else { return nil }
        let numbers = shownRounds(amounts, isRange: isRange).map {
            number(of: part, round: $0, locale: locale)
        }
        let text = numbers.joined(separator: isRange || !isListed ? "–" : ", ")
        guard part == .weight, let unit = plan.weight?.unit.rawValue else { return text }
        return text + noBreakSpace + unit
    }

    /// The sets that differ in words, for VoiceOver, the last with its unit: "12, 10, and 8
    /// reps", "30, 35, and 40 pounds", "30 seconds, 45 seconds, and 1 minute"; as a range, "6 to
    /// 12 reps"; nil where every set is alike.
    func spokenVariedText(of part: PlanPart, locale: Locale) -> String? {
        guard let amounts = variedAmounts(of: part) else { return nil }
        let shown = shownRounds(amounts)
        let texts = shown.enumerated().map { index, round in
            index == shown.count - 1 || (part == .target && plan.target.isTime)
                ? at(round: round).spokenPlain(part, locale: locale)
                : number(of: part, round: round, locale: locale)
        }
        return isListed ? texts.formatted(.list(type: .and).locale(locale))
            : texts.joined(separator: " to ")
    }

    /// The rounds a value reads, whose numbers are `amounts`: every one, or its lowest then its
    /// highest.
    private func shownRounds(_ amounts: [Double], isRange: Bool = false) -> [Int] {
        guard isRange || !isListed else { return Array(rounds) }
        let byAmount = amounts.indices.sorted { amounts[$0] < amounts[$1] }
        return [byAmount.first, byAmount.last].compactMap { $0.map { $0 + 1 } }
    }

    /// A set's number alone: "12", "35", "1m 30s".
    private func number(of part: PlanPart, round: Int, locale: Locale) -> String {
        let numbers = plannedNumbers(round: round)
        return part == .weight ? numbers.weight?.number(locale: locale) ?? ""
            : numbers.target.number(locale: locale)
    }

    /// The reps or time, or the weight, in words, with nothing of what it is for.
    private func spokenPlain(_ part: PlanPart, locale: Locale) -> String {
        part == .weight ? plan.weight?.spokenText(locale: locale) ?? ""
            : plan.target.spokenText(locale: locale)
    }
}
