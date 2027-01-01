import Foundation

// How a finished exercise's sheet reads its numbers (`SetsDraft`), as a plan's row reads its own
// (`WorkoutExercise.value(of:)`), and a set whose sides differ as its left and its right.

extension SetsDraft {
    /// A part's value where no set's sides differ (`sidesValue(of:)`): its one number, or each
    /// set's, "8, 8, 6", "30, 27.5 lb"; for more sets than a line lists, or in place of the list
    /// where that doesn't fit (`short`), their range, "6–8". `dialed`, in the shape a ruler sets
    /// it in.
    public func value(
        of part: PlanPart,
        dialed: Bool = false,
        locale: Locale = .current,
    ) -> (full: String, short: String?) {
        guard let row = constantRow(part) else { return (loggedValue(of: part, locale: locale), nil)
        }
        let sets = shownNumbers(of: part)
        let all = sets.joined().compactMap(\.self)
        guard isVariable(part), dialed || all.variedAmounts(of: part) != nil else {
            let alike = all.first.map(row.at) ?? row
            return (
                dialed ? alike.dialedValue(of: part, locale: locale)
                    : alike.value(of: part, locale: locale),
                nil,
            )
        }
        let range = all.variedText(of: part, isRange: true, dialed: dialed, locale: locale)
            .map { row.qualified($0, part) }
        let isListed = sets.count <= (dialed ? [SetNumbers].mostListedDialed
            : [SetNumbers].mostListed)
        guard isListed || range == nil else { return (range ?? "", nil) }
        return (
            row.qualified(Self.list(sets, of: part, dialed: dialed, locale: locale), part),
            range,
        )
    }

    /// In place of a part's value, the first set whose sides differ, left then right: "8" and
    /// "6", "30" and "27.5 lb", the unit once, after the last; nil for a side never logged. Nil
    /// where no set's do, one taken apart but still alike included.
    public func sidesValue(
        of part: PlanPart,
        dialed: Bool = false,
        locale: Locale = .current,
    ) -> [(side: Side, value: String?)]? {
        guard let row = constantRow(part),
              let sides = Self.differing(in: shownNumbers(of: part), part)
        else { return nil }
        let last = sides.lastIndex { $0 != nil }
        return zip(Side.allCases, sides.indices).map { side, index in
            (side, sides[index].map { numbers in
                let number = numbers.lineValue(of: part, dialed: dialed, locale: locale)
                guard index == last else { return number }
                let unit = numbers.unit(of: part, dialed: dialed, locale: locale)
                return row.qualified(number + unit, part)
            })
        }
    }

    /// The same in words, for VoiceOver: "8 reps", "8, 8, and 6 reps", or, with a set's sides
    /// apart, "8 reps, left 8 reps and right 6 reps, and 8 reps".
    public func spokenValue(of part: PlanPart, locale: Locale = .current) -> String {
        guard let row = constantRow(part) else { return loggedValue(of: part, locale: locale) }
        let sets = shownNumbers(of: part)
        func spoken(_ numbers: [SetNumbers]) -> String {
            row.qualified(numbers.spokenText(of: part, locale: locale), part, spoken: true)
        }
        guard isVariable(part), sets.contains(where: { $0.count > 1 }) else {
            return spoken(sets.joined().compactMap(\.self))
        }
        return sets.map { sides in
            guard sides.count > 1 else { return spoken(sides.compactMap(\.self)) }
            return zip(Side.allCases, sides).map { side, numbers in
                "\(side.rawValue) \(numbers.map { spoken([$0]) } ?? "not logged")"
            }
            .formatted(.list(type: .and).locale(locale))
        }
        .formatted(.list(type: .and).locale(locale))
    }

    /// The number at `place` alone, as its line reads it: "8", "27.5", "1m 0s"; nil for a side
    /// never logged.
    public func lineValue(
        of part: PlanPart,
        at place: Place,
        locale: Locale = .current,
    ) -> String? {
        numbers(of: part, at: place)?.lineValue(of: part, dialed: true, locale: locale)
    }

    /// What was logged of an exercise whose sets can't be changed, since deleted or with no
    /// weight now: its measure's name and the numbers, then its weight.
    public func loggedValues(locale: Locale = .current) -> [(label: String, value: String)] {
        guard let first = logged.lazy.flatMap(\.sides).compactMap(\.numbers).first
        else { return [] }
        return [(first.target.measure.name, loggedValue(of: .target, locale: locale))]
            + (first.weight == nil ? [] : [("Weight", loggedValue(of: .weight, locale: locale))])
    }

    private func loggedValue(of part: PlanPart, locale: Locale) -> String {
        let sets = logged.map { $0.sides.map(\.numbers) }
        let all = sets.joined().compactMap(\.self)
        guard all.variedAmounts(of: part) != nil || hasGap(sets), all.isListed else {
            return Self.differing(in: sets, part)
                .map { Self.list([$0], of: part, dialed: false, locale: locale) }
                ?? all.variedText(of: part, locale: locale)
                ?? Self.list([all.prefix(1).map(\.self)], of: part, dialed: false, locale: locale)
        }
        return Self.list(sets, of: part, dialed: false, locale: locale)
    }

    /// Each set's numbers as its lines have them: one, or its left and its right.
    private func shownNumbers(of part: PlanPart) -> [[SetNumbers?]] {
        logged.indices.map { set in
            let sides = isVariable(part) && isSplit(set, part) ? logged[set].sides.count : 1
            return (0 ..< sides).map { numbers(of: part, at: Place(set: set, side: $0)) }
        }
    }

    private func hasGap(_ sets: [[SetNumbers?]]) -> Bool {
        sets.joined().contains { $0 == nil }
    }

    /// The first set whose sides differ, one never logged included.
    private static func differing(
        in sets: [[SetNumbers?]],
        _ part: PlanPart,
    ) -> [SetNumbers?]? {
        sets.first { sides in
            sides.count > 1 && sides[0]?.amount(of: part) != sides[1]?.amount(of: part)
        }
    }

    /// Each set's number, the sides that differ as both, and the unit once, after the last.
    private static func list(
        _ sets: [[SetNumbers?]],
        of part: PlanPart,
        dialed: Bool,
        locale: Locale,
    ) -> String {
        let texts = sets.map { sides in
            bothSides(sides.map { $0?.lineValue(of: part, dialed: dialed, locale: locale) ?? "–" })
        }
        let last = sets.joined().compactMap(\.self).last
        return texts.joined(separator: ", ")
            + (last?.unit(of: part, dialed: dialed, locale: locale) ?? "")
    }
}

extension SetNumbers {
    /// What follows the last number of a list: " lb", " mi"; nothing for reps, which their label
    /// names, or a time, which has its units in it.
    fileprivate func unit(of part: PlanPart, dialed: Bool, locale: Locale) -> String {
        let whole: String? = if part == .weight {
            weight?.text(locale: locale, decimals: Self.decimals(dialed: dialed))
        } else if case let .distance(distance) = target {
            distance.text(dialed: dialed, locale: locale)
        } else {
            nil
        }
        let number = lineValue(of: part, dialed: dialed, locale: locale)
        return whole.map { String($0.dropFirst(number.count)) } ?? ""
    }
}
