import Foundation

// How values read where sets differ, a row's as planned (`SetValues`) or an exercise's as done:
// each set's number, or, for more sets than a line holds or where a line is short, the lowest and
// highest.

/// A set's numbers for each of several sets, the first first.
extension [SetNumbers] {
    /// Up to this many sets read one by one, "12, 10, 8"; more read as their range, "6–12".
    private static let mostListed = 5

    /// The same in its rulers' shapes, which are wider.
    private static let mostListedDialed = 3

    /// Whether the sets are few enough to read one by one.
    var isListed: Bool {
        isListed(dialed: false)
    }

    private func isListed(dialed: Bool) -> Bool {
        count <= (dialed ? Self.mostListedDialed : Self.mostListed)
    }

    /// The reps, the seconds, or the distance or the weight in its unit, of each set.
    func amounts(of part: PlanPart) -> [Double] {
        map { $0.amount(of: part) }
    }

    /// `amounts(of:)` where they differ; nil where every set is alike, which reads as one number.
    func variedAmounts(of part: PlanPart) -> [Double]? {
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
        let isRange = isRange || !isListed(dialed: dialed)
        guard let amounts = variedAmounts(of: part) ??
            (dialed && !isRange ? amounts(of: part) : nil)
        else { return nil }
        let shown = shownSets(amounts, isRange: isRange)
        return shown.enumerated().map { index, numbers in
            numbers.lineValue(
                of: part,
                dialed: dialed,
                hasUnit: index == shown.count - 1,
                locale: locale,
            )
        }
        .joined(separator: isRange ? "–" : ", ")
    }

    /// The target, or the weight, in words, for VoiceOver, with nothing of what it is for:
    /// "10 reps"; where the sets differ, each one's, the last with its unit, "12, 10, and 8
    /// reps", "30, 35, and 40 pounds", "30 seconds, 45 seconds, and 1 minute"; or their range,
    /// "6 to 12 reps".
    func spokenText(of part: PlanPart, locale: Locale) -> String {
        let shown = variedAmounts(of: part).map { shownSets($0, isRange: !isListed) }
            ?? Array(prefix(1))
        let texts = shown.enumerated().map { index, numbers in
            let isLast = index == shown.count - 1
            guard part == .weight else {
                return isLast || numbers.target.isTime ? numbers.target.spokenText(locale: locale)
                    : numbers.lineValue(of: part, locale: locale)
            }
            return isLast ? numbers.weight?.spokenText(locale: locale) ?? ""
                : numbers.weight?.number(locale: locale) ?? ""
        }
        return isListed ? texts.formatted(.list(type: .and).locale(locale))
            : texts.joined(separator: " to ")
    }

    /// The sets a value reads, whose numbers are `amounts`: every one, or, as a range, its
    /// lowest then its highest.
    private func shownSets(_ amounts: [Double], isRange: Bool) -> [SetNumbers] {
        guard isRange else { return self }
        let byAmount = amounts.indices.sorted { amounts[$0] < amounts[$1] }
        return [byAmount.first, byAmount.last].compactMap { $0.map { self[$0] } }
    }
}

extension SetNumbers {
    private static func decimals(dialed: Bool) -> ClosedRange<Int> {
        dialed ? 1 ... 2 : 0 ... 2
    }

    /// The target's number alone, or the weight's: "12", "35", "1m 30s"; with `dialed`, in the
    /// one shape it keeps while a ruler sets it, "35.0", "1m 0s". With `hasUnit`, as the last of
    /// several that share one, "35 lb", "1.5 mi": reps are named by their label, and a time has
    /// its units in it.
    func lineValue(
        of part: PlanPart,
        dialed: Bool = false,
        hasUnit: Bool = false,
        locale: Locale,
    ) -> String {
        if part == .weight {
            let decimals = Self.decimals(dialed: dialed)
            if hasUnit { return weight?.text(locale: locale, decimals: decimals) ?? "" }
            return weight?.number(locale: locale, decimals: decimals) ?? ""
        }
        return switch target {
        case let .time(seconds) where dialed:
            WorkoutExercise.dialedTimeParts(seconds, locale: locale).text
        case let .distance(distance) where hasUnit: distance.text(dialed: dialed, locale: locale)
        case let .distance(distance): distance.number(dialed: dialed, locale: locale)
        case .reps, .time: target.number(locale: locale)
        }
    }
}

extension WorkoutExercise {
    /// The numbers each set is planned at, the first first.
    var plannedSets: [SetNumbers] {
        rounds.map(plannedNumbers)
    }

    /// Its Variable part as one value (`[SetNumbers].variedText(of:isRange:dialed:locale:)`);
    /// nil for a Constant one, which reads as one number.
    func variedText(
        of part: PlanPart,
        isRange: Bool = false,
        dialed: Bool = false,
        locale: Locale,
    ) -> String? {
        guard isVariable(part) else { return nil }
        return plannedSets.variedText(of: part, isRange: isRange, dialed: dialed, locale: locale)
    }

    /// A set's number alone, as its line in the row's sheet reads it: "12", "35", "1m 30s"; with
    /// `dialed`, in the one shape it keeps while a ruler sets it, "35.0", "1m 0s".
    public func lineValue(
        of part: PlanPart,
        round: Int,
        dialed: Bool = false,
        locale: Locale = .current,
    ) -> String {
        plannedNumbers(round: round).lineValue(of: part, dialed: dialed, locale: locale)
    }

    /// The target, or the weight, in words, for VoiceOver, with nothing of what it is for
    /// (`[SetNumbers].spokenText(of:locale:)`).
    func spokenText(of part: PlanPart, locale: Locale) -> String {
        plannedSets.spokenText(of: part, locale: locale)
    }
}
