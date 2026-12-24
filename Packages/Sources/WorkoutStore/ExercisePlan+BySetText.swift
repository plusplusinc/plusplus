import Foundation

// How a value reads where its sets differ (`SetValues`): each set's number, or, for more sets
// than a line holds or where a line is short, the lowest and highest.

extension WorkoutExercise {
    /// Up to this many sets read one by one, "12, 10, 8"; more read as their range, "6–12".
    private static let mostListed = 5

    /// The same in its rulers' shapes, which are wider.
    private static let mostListedDialed = 3

    /// Whether its sets are few enough to read one by one.
    var isListed: Bool {
        plan.sets <= Self.mostListed
    }

    /// The reps, the seconds, or the distance or the weight in its unit, each set is planned at,
    /// the first first.
    func amounts(of part: PlanPart) -> [Double] {
        rounds.map { round in
            let numbers = plannedNumbers(round: round)
            return part == .weight ? numbers.weight?.amount ?? 0 : numbers.target.shownAmount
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
    /// every set is alike. With `dialed`, in the shape each keeps while a ruler sets it, "30.0,
    /// 35.0, 40.0 lb", and listed even where they are alike, so a drag past another set's number
    /// doesn't fold the list up.
    func variedText(
        of part: PlanPart,
        isRange: Bool = false,
        dialed: Bool = false,
        locale: Locale,
    ) -> String? {
        guard isVariable(part) else { return nil }
        let isRange = isRange || plan.sets > (dialed ? Self.mostListedDialed : Self.mostListed)
        guard let amounts = variedAmounts(of: part) ??
            (dialed && !isRange ? amounts(of: part) : nil)
        else { return nil }
        let shown = shownRounds(amounts, isRange: isRange)
        return shown.enumerated().map { index, round in
            // The last weight or distance brings the unit for them all.
            if index == shown.count - 1 {
                let numbers = plannedNumbers(round: round)
                if part == .weight {
                    return numbers.weight?
                        .text(locale: locale, decimals: Self.decimals(dialed: dialed)) ?? ""
                }
                if case let .distance(distance) = numbers.target {
                    return distance.text(dialed: dialed, locale: locale)
                }
            }
            return lineValue(of: part, round: round, dialed: dialed, locale: locale)
        }
        .joined(separator: isRange ? "–" : ", ")
    }

    private static func decimals(dialed: Bool) -> ClosedRange<Int> {
        dialed ? 1 ... 2 : 0 ... 2
    }

    /// A set's number alone, as its line in the row's sheet reads it: "12", "35", "1m 30s"; with
    /// `dialed`, in the one shape it keeps while a ruler sets it, "35.0", "1m 0s".
    public func lineValue(
        of part: PlanPart,
        round: Int,
        dialed: Bool = false,
        locale: Locale = .current,
    ) -> String {
        let numbers = plannedNumbers(round: round)
        if part == .weight {
            return numbers.weight?
                .number(locale: locale, decimals: Self.decimals(dialed: dialed)) ?? ""
        }
        return switch numbers.target {
        case let .time(seconds) where dialed: Self.dialedTimeParts(seconds, locale: locale).text
        case let .distance(distance): distance.number(dialed: dialed, locale: locale)
        case .reps, .time: numbers.target.number(locale: locale)
        }
    }

    /// The target, or the weight, in words, for VoiceOver, with nothing of what it is for:
    /// "10 reps"; where the sets differ, each one's, the last with its unit, "12, 10, and 8
    /// reps", "30, 35, and 40 pounds", "30 seconds, 45 seconds, and 1 minute"; or their range,
    /// "6 to 12 reps".
    func spokenText(of part: PlanPart, locale: Locale) -> String {
        let shown = variedAmounts(of: part).map { shownRounds($0, isRange: !isListed) } ?? [1]
        let texts = shown.enumerated().map { index, round in
            let numbers = plannedNumbers(round: round)
            let isLast = index == shown.count - 1
            guard part == .weight else {
                return isLast || numbers.target.isTime ? numbers.target.spokenText(locale: locale)
                    : lineValue(of: part, round: round, locale: locale)
            }
            return isLast ? numbers.weight?.spokenText(locale: locale) ?? ""
                : numbers.weight?.number(locale: locale) ?? ""
        }
        return isListed ? texts.formatted(.list(type: .and).locale(locale))
            : texts.joined(separator: " to ")
    }

    /// The rounds a value reads, whose numbers are `amounts`: every one, or, as a range, its
    /// lowest then its highest.
    private func shownRounds(_ amounts: [Double], isRange: Bool) -> [Int] {
        guard isRange else { return Array(rounds) }
        let byAmount = amounts.indices.sorted { amounts[$0] < amounts[$1] }
        return [byAmount.first, byAmount.last].compactMap { $0.map { $0 + 1 } }
    }
}
