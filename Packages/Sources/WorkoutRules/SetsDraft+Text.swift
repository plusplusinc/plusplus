import Foundation

// How a finished exercise's sheet reads its numbers (`SetsDraft`), as a plan's row reads its own
// (`WorkoutExercise.value(of:)`), and a set whose sides differ as its left and its right.

extension SetsDraft {
    /// A part's value where no set's sides differ (`sidesValue(of:)`): its one number, or each
    /// set's, "8, 8, 6", "30, 27.5 lb"; for more sets than a line lists, or in place of the list
    /// where that doesn't fit (`short`), their range, "6–8"; each with what it counts where they
    /// count different things, "1.5 mi, 10 reps". `dialed`, in the shape a ruler sets
    /// it in.
    public func value(
        of part: PlanPart,
        dialed: Bool = false,
        locale: Locale = .current,
    ) -> (full: String, short: String?) {
        guard let row = constantRow(part) else { return ("", nil) }
        let numbers = shownNumbers(of: part).compactMap { $0[0] }
        if isVariable(part), isMixed(part) {
            return (numbers.map { $0.target.text(locale: locale) }.joined(separator: ", "), nil)
        }
        guard isVariable(part),
              let full = numbers.variedText(of: part, dialed: dialed, locale: locale)
        else {
            let alike = numbers.first.map(row.at) ?? row
            return (
                dialed ? alike.dialedValue(of: part, locale: locale)
                    : alike.value(of: part, locale: locale),
                nil,
            )
        }
        let range = numbers.variedText(of: part, isRange: true, dialed: dialed, locale: locale)
        return (
            row.qualified(full, part),
            range == full ? nil : range.map { row.qualified($0, part) },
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
        let texts = Self.texts(sides, of: part, dialed: dialed, hasUnit: true, locale: locale)
        let last = texts.lastIndex { $0 != nil }
        return zip(Side.allCases, texts.indices).map { side, index in
            (side, index == last ? texts[index].map { row.qualified($0, part) } : texts[index])
        }
    }

    /// The same in words, for VoiceOver: "8 reps", "8, 8, and 6 reps", or, with a set's sides
    /// apart, "8 reps, left 8 reps and right 6 reps, and 8 reps".
    public func spokenValue(of part: PlanPart, locale: Locale = .current) -> String {
        guard let row = constantRow(part) else { return "" }
        let sets = shownNumbers(of: part)
        func spoken(_ numbers: [SetNumbers]) -> String {
            row.qualified(numbers.spokenText(of: part, locale: locale), part, spoken: true)
        }
        guard isVariable(part) else { return spoken([row.plannedNumbers(round: 1)]) }
        guard isMixed(part) || sets.contains(where: { $0.count > 1 }) else {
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

    /// What was logged that no set has to change, its exercise since deleted or with no weight
    /// now: its measure's name and the numbers, then its weight.
    public func loggedValues(locale: Locale = .current) -> [(label: String, value: String)] {
        let all = logged.flatMap(\.sides).compactMap(\.numbers)
        let parts = parts
        var values: [(label: String, value: String)] = []
        if let first = all.first, !parts.contains(.target) {
            values.append((first.target.measure.name, loggedValue(of: .target, locale: locale)))
        }
        if all.contains(where: { $0.weight != nil }), !parts.contains(.weight) {
            values.append(("Weight", loggedValue(of: .weight, locale: locale)))
        }
        return values
    }

    private func loggedValue(of part: PlanPart, locale: Locale) -> String {
        let sets = logged.map { set in
            set.sides.map { side in
                side.numbers.flatMap { part == .weight && $0.weight == nil ? nil : $0 }
            }
        }
        let all = sets.joined().compactMap(\.self)
        guard all.variedAmounts(of: part) != nil || hasGap(sets), all.isListed else {
            return Self.differing(in: sets, part)
                .map { Self.list([$0], of: part, locale: locale) }
                ?? all.variedText(of: part, locale: locale)
                ?? Self.list([all.prefix(1).map(\.self)], of: part, locale: locale)
        }
        return Self.list(sets, of: part, locale: locale)
    }

    /// Each set's numbers as its lines have them: one, or its left and its right.
    private func shownNumbers(of part: PlanPart) -> [[SetNumbers?]] {
        logged.indices.map { set in
            let sides = isVariable(part) && isSplit(set, part) ? logged[set].sides.count : 1
            return (0 ..< sides).map { numbers(of: part, at: Place(set: set, side: $0)) }
        }
    }

    /// Whether its sets count different things: its exercise was given another measure between
    /// them.
    private func isMixed(_ part: PlanPart) -> Bool {
        part == .target
            && Set(logged.flatMap(\.sides).compactMap(\.numbers?.target.measure)).count > 1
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

    /// Each set's number, the sides that differ as both, and the unit once, by the last.
    private static func list(
        _ sets: [[SetNumbers?]],
        of part: PlanPart,
        locale: Locale,
    ) -> String {
        let last = sets.lastIndex { $0.contains { $0 != nil } }
        return sets.enumerated().map { index, sides in
            let shown = differing(in: [sides], part) ?? Array(sides.prefix(1))
            return texts(shown, of: part, hasUnit: index == last, locale: locale)
                .map { $0 ?? "–" }
                .joined(separator: "/")
        }
        .joined(separator: ", ")
    }

    /// Each side's number, with `hasUnit` the last one logged bringing the unit for both.
    private static func texts(
        _ sides: [SetNumbers?],
        of part: PlanPart,
        dialed: Bool = false,
        hasUnit: Bool,
        locale: Locale,
    ) -> [String?] {
        let last = sides.lastIndex { $0 != nil }
        return sides.enumerated().map { index, numbers in
            numbers?.lineValue(
                of: part,
                dialed: dialed,
                hasUnit: hasUnit && index == last,
                locale: locale,
            )
        }
    }
}
