import Foundation

// How a plan reads: on its row, and to VoiceOver. Every number carries its unit
// but the sets count, joined by a no-break space so a line never breaks between them, and says
// whether it's per side: the reps or time, or a pair's weight ("20 lb/side").

let noBreakSpace = "\u{00A0}"

/// "/side", its word joiners keeping "lb/side" whole where a line breaks: it broke after the slash.
let wholeSide = "\u{2060}/\u{2060}side"

/// What a line of sets says of the exercise beside its numbers.
struct SetsQualifier {
    var isPerSide: Bool
    var load: Load?

    /// `text` followed by what a part's number is for, if anything: "per side" after reps or a
    /// time done one side at a time, "/side" after a pair's weight ("20 lb/side"), spoken
    /// "per side".
    func qualified(_ text: String, _ part: PlanPart, spoken: Bool = false) -> String {
        switch part {
        case .sets, .rest: text
        case .target: isPerSide ? text + " per side" : text
        case .weight: load == .pair ? text + (spoken ? " per side" : "/side") : text
        }
    }
}

extension [SetNumbers] {
    /// Sets in a line's parts: how many and the reps, time, or distance, then the weight if they
    /// have one. "3 × 10 reps per side", "50 lb"; where they differ, each set's number, which
    /// count the sets themselves, "12, 10, 8 reps", "30, 35, 40 lb", or for more than
    /// `mostListed` sets their range after the count, "6 × 6–12 reps". Not `counted`, the numbers
    /// alone, "10 reps per side", "50 lb".
    func lineParts(
        _ qualifier: SetsQualifier,
        counted: Bool = true,
        locale: Locale,
    ) -> [String] {
        guard let first else { return [] }
        let sets = counted ? "\(count.localized(locale))\(noBreakSpace)×\(noBreakSpace)" : ""
        // A time carries its unit in each number, and a distance in its last.
        let unit = first.target.measure == .reps ? noBreakSpace + "reps" : ""
        let amount = variedText(of: .target, locale: locale).map {
            (isListed ? "" : sets) + $0 + unit
        } ?? (count > 1 ? sets : "") + first.target.text(locale: locale)
        let weight = variedText(of: .weight, locale: locale)
            ?? first.weight?.text(locale: locale)
        return [qualifier.qualified(amount, .target)]
            + (weight.map { [qualifier.qualified($0, .weight)] } ?? [])
    }

    /// The same in words, for VoiceOver: "3 sets of 10 reps per side, 50 pounds"; where the sets
    /// differ, "3 sets: 12, 10, and 8 reps; 30, 35, and 40 pounds".
    func spokenLine(_ qualifier: SetsQualifier, locale: Locale) -> String {
        let varies = variedAmounts(of: .target) != nil
        let sets = count.localized(locale) + (varies ? " sets: " : " sets of ")
        let amount = (count > 1 ? sets : "")
            + qualifier.qualified(spokenText(of: .target, locale: locale), .target)
        guard first?.weight != nil else { return amount }
        let isListOfLists = varies || variedAmounts(of: .weight) != nil
        return amount + (isListOfLists ? "; " : ", ")
            + qualifier.qualified(spokenText(of: .weight, locale: locale), .weight, spoken: true)
    }
}

extension WorkoutExercise {
    private var qualifier: SetsQualifier {
        SetsQualifier(isPerSide: exercise.isPerSide, load: exercise.load)
    }

    /// The row's detail line in parts, its sets as planned (`[SetNumbers].lineParts`): "3 × 10
    /// reps per side", "50 lb".
    public func detailParts(locale: Locale = .current) -> [String] {
        plannedSets.lineParts(qualifier, locale: locale)
    }

    /// Its reps, time, or distance, then its weight where it has one, without its sets: "10 reps
    /// per side", "50 lb".
    func numberParts(locale: Locale) -> [NextText] {
        let sets = plannedSets
        let spoken = [
            qualified(sets.spokenText(of: .target, locale: locale), .target),
            qualified(sets.spokenText(of: .weight, locale: locale), .weight, spoken: true),
        ]
        return zip(sets.lineParts(qualifier, counted: false, locale: locale), spoken)
            .map { NextText(text: $0, spoken: $1) }
    }

    /// The detail line in words, for VoiceOver: "3 sets of 10 reps per side, 50 pounds"; where
    /// its sets differ, "3 sets: 12, 10, and 8 reps; 30, 35, and 40 pounds".
    public func spokenDetail(locale: Locale = .current) -> String {
        plannedSets.spokenLine(qualifier, locale: locale)
    }

    /// `SetsQualifier.qualified(_:_:spoken:)` for this row's exercise.
    func qualified(_ text: String, _ part: PlanPart, spoken: Bool = false) -> String {
        qualifier.qualified(text, part, spoken: spoken)
    }

    /// A weight shows only on an exercise that holds one, in the exercise's unit
    /// (`Exercise.weightUnit`), whatever unit it is stored in.
    var shownWeight: Weight? {
        exercise.load == nil ? nil : plan.weight?.shown(in: exercise.weightUnit)
    }

    /// The Constant target, a distance in the exercise's unit (`Exercise.distanceUnit`).
    public var shownTarget: SetTarget {
        plan.target.shown(in: exercise.distanceUnit)
    }
}

extension SetTarget {
    /// "1 rep", "10 reps", "30s", "1m 35s", "2m", "1.5 mi".
    func text(locale: Locale) -> String {
        switch self {
        case let .reps(reps): counted(reps, "rep", "reps", locale: locale)
            .replacing(" ", with: noBreakSpace)
        case let .time(seconds): TimeText.text(seconds: seconds, locale: locale)
        case let .distance(distance): distance.text(locale: locale)
        }
    }

    /// "1 rep", "10 reps", "45 seconds", "2 minutes", "2 minutes, 30 seconds", "1.5 miles".
    func spokenText(locale: Locale) -> String {
        switch self {
        case let .reps(reps):
            counted(reps, "rep", "reps", locale: locale)
        case let .time(seconds):
            TimeText.spoken(seconds: seconds, locale: locale)
        case let .distance(distance):
            distance.spokenText(locale: locale)
        }
    }
}

extension Weight {
    /// The number alone, as the current exercise shows it large beside its unit: "50",
    /// "142.5", "1.25", no trailing zeros, at most two decimals; one converted from the other
    /// unit, at most one, "61.2".
    func number(locale: Locale, decimals: ClosedRange<Int> = 0 ... 2) -> String {
        amount.formatted(.number.precision(.fractionLength(shown(decimals))).locale(locale))
    }

    private func shown(_ decimals: ClosedRange<Int>) -> ClosedRange<Int> {
        isConverted ? decimals.clamped(to: 0 ... 1) : decimals
    }

    /// As the system writes a mass at the abbreviated width, in its own unit: "50 lb",
    /// "2.5 kg"; with `decimals` 1 ... 2, "50.0 lb"; "27,5 lb" in de_DE. Joined by a no-break
    /// space.
    func text(locale: Locale, decimals: ClosedRange<Int> = 0 ... 2) -> String {
        formatted(width: .abbreviated, locale: locale, decimals: decimals)
            .replacing(" ", with: noBreakSpace)
    }

    /// The same at the wide width, for VoiceOver: "50 pounds", "1 pound", "2.5 kilograms".
    func spokenText(locale: Locale) -> String {
        formatted(width: .wide, locale: locale, decimals: 0 ... 2)
    }

    /// `usage: .asProvided` keeps the weight's own unit: the default converts to the region's.
    private func formatted(
        width: Measurement<UnitMass>.FormatStyle.UnitWidth,
        locale: Locale,
        decimals: ClosedRange<Int>,
    ) -> String {
        let mass = Measurement(value: amount, unit: unit == .pounds ? UnitMass.pounds : .kilograms)
        return mass.formatted(.measurement(
            width: width,
            usage: .asProvided,
            numberFormatStyle: .number.precision(.fractionLength(shown(decimals))),
        ).locale(locale))
    }
}

/// A time as a value writes it, in its parts: its units in order, then any words after them
/// ("per side"), or words in place of a time ("None"). An open row rolls each unit on its own,
/// kept by its `id`, so it takes these parts, never its text read back.
public struct TimeParts: Sendable, Equatable {
    /// A unit as the formatter wrote it: its number, "1", and its unit's text with what the
    /// formatter put before the next unit, "m" and a no-break space. Its `id`, "minutes" or
    /// "seconds", stays as the time changes shape ("55s" to "0m 55s").
    public struct Unit: Sendable, Equatable {
        public let id: String
        public internal(set) var number: String
        public internal(set) var unit: String
    }

    public let units: [Unit]
    public let words: String?

    /// "1m 35s", "1m 0s per side", "None": its units and words as written.
    public var text: String {
        units.map { $0.number + $0.unit }.joined() + (words ?? "")
    }

    /// The same time with `words` after it, its last unit taking a no-break space before them,
    /// so a row lays the words out as a piece of their own.
    func with(words: String) -> Self {
        var units = units
        if !units.isEmpty {
            units[units.count - 1].unit += noBreakSpace
        }
        return Self(units: units, words: words)
    }
}

/// A time as the system writes it, in minutes and seconds: a value at the narrow width, a
/// sentence condensed, speech in full words.
enum TimeText {
    /// "30s", "1m 35s", "2m", "60m" in en_US; "1min 35s" in de_DE. Its parts joined by no-break
    /// spaces, so a line never breaks inside a time.
    static func text(seconds: Int, locale: Locale) -> String {
        parts(seconds: seconds, locale: locale).text
    }

    /// `text`'s time in its parts; with `bothUnits`, both units always, a zero one too: "0m 45s",
    /// "1m 0s", "0m 0s"; "1min 0s" in de_DE. Each unit is what the
    /// formatter marked as that duration field, its number what it marked as the value, so no
    /// locale's spacing or unit words are guessed at.
    static func parts(seconds: Int, bothUnits: Bool = false, locale: Locale) -> TimeParts {
        let written = Duration.seconds(seconds).formatted(
            .units(
                allowed: [.minutes, .seconds],
                width: .narrow,
                zeroValueUnits: bothUnits ? .show(length: 1) : .hide,
            )
            .locale(locale)
            .attributed,
        )
        var units: [TimeParts.Unit] = []
        // Anything a locale writes before its first unit leads that unit's number.
        var leading = ""
        var field: AttributeScopes.FoundationAttributes.DurationFieldAttribute.Field?
        for run in written.runs {
            let text = String(written[run.range].characters).replacing(" ", with: noBreakSpace)
            if let runField = run.durationField, runField != field {
                field = runField
                units.append(.init(id: id(of: runField), number: leading, unit: ""))
                leading = ""
            }
            guard !units.isEmpty else {
                leading += text
                continue
            }
            if run.measurement == .value {
                units[units.count - 1].number += text
            } else {
                units[units.count - 1].unit += text
            }
        }
        return TimeParts(units: units, words: nil)
    }

    private static func id(
        of field: AttributeScopes.FoundationAttributes.DurationFieldAttribute.Field,
    ) -> String {
        field == .minutes ? "minutes" : "seconds"
    }

    /// A time inside a sentence, at the condensed width: "45 sec", "1 min 35 sec", "0 sec";
    /// "1 Min. 35 Sek." in de_DE. Joined by no-break spaces.
    static func inSentence(seconds: Int, locale: Locale) -> String {
        formatted(seconds, width: .condensedAbbreviated, locale: locale)
    }

    /// Minutes and seconds at `width`, joined by no-break spaces.
    private static func formatted(
        _ seconds: Int,
        width: Duration.UnitsFormatStyle.UnitWidth,
        locale: Locale,
    ) -> String {
        Duration.seconds(seconds)
            .formatted(.units(allowed: [.minutes, .seconds], width: width).locale(locale))
            .replacing(" ", with: noBreakSpace)
    }

    /// In words, for VoiceOver, at the wide width: "45 seconds", "1 minute, 35 seconds",
    /// "2 minutes"; "1 Minute und 35 Sekunden" in de_DE.
    static func spoken(seconds: Int, locale: Locale) -> String {
        Duration.seconds(seconds)
            .formatted(.units(allowed: [.minutes, .seconds], width: .wide).locale(locale))
    }
}

func counted(_ count: Int, _ one: String, _ many: String, locale: Locale) -> String {
    "\(count.localized(locale)) \(count == 1 ? one : many)"
}
