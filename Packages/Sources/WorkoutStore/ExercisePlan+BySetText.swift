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

    /// The reps or seconds, or the weight in its unit, each set is planned at, the first first.
    func amounts(of part: PlanPart) -> [Double] {
        rounds.map { round in
            let numbers = plannedNumbers(round: round)
            return part == .weight ? numbers.weight?.amount ?? 0 : Double(numbers.target.amount)
        }
    }

    /// `amounts(of:)` where the part is Variable and they differ; nil where every set is alike,
    /// which reads as one number.
    func variedAmounts(of part: PlanPart) -> [Double]? {
        guard isVariable(part) else { return nil }
        let amounts = amounts(of: part)
        return amounts.allSatisfy { $0 == amounts.first } ? nil : amounts
    }

    /// The sets that differ as one value: "12, 10, 8", "30, 35, 40 lb", "30s, 45s, 1m"; as a
    /// range for more than `mostListed` of them or with `isRange`, "8–12", "30–40 lb"; nil where
    /// every set is alike.
    func variedText(of part: PlanPart, isRange: Bool = false, locale: Locale) -> String? {
        guard let amounts = variedAmounts(of: part) else { return nil }
        let shown = shownRounds(amounts, isRange: isRange)
        return shown.enumerated().map { index, round in
            let numbers = plannedNumbers(round: round)
            guard part == .weight else { return numbers.target.number(locale: locale) }
            return index == shown.count - 1 ? numbers.weight?.text(locale: locale) ?? ""
                : numbers.weight?.number(locale: locale) ?? ""
        }
        .joined(separator: isRange || !isListed ? "–" : ", ")
    }

    /// The reps or time, or the weight, in words, for VoiceOver, with nothing of what it is for:
    /// "10 reps"; where the sets differ, each one's, the last with its unit, "12, 10, and 8
    /// reps", "30, 35, and 40 pounds", "30 seconds, 45 seconds, and 1 minute"; or their range,
    /// "6 to 12 reps".
    func spokenText(of part: PlanPart, locale: Locale) -> String {
        let shown = variedAmounts(of: part).map { shownRounds($0) } ?? [1]
        let texts = shown.enumerated().map { index, round in
            let numbers = plannedNumbers(round: round)
            let isLast = index == shown.count - 1
            guard part == .weight else {
                return isLast || numbers.target.isTime ? numbers.target.spokenText(locale: locale)
                    : numbers.target.number(locale: locale)
            }
            return isLast ? numbers.weight?.spokenText(locale: locale) ?? ""
                : numbers.weight?.number(locale: locale) ?? ""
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
}
