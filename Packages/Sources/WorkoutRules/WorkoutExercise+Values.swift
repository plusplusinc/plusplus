import Foundation

// A row's values one part at a time, as its sheet shows them and steps them.

extension WorkoutExercise {
    /// What a part is called: "Sets", "Reps", "Time", or "Distance", "Weight".
    public func label(of part: PlanPart) -> String {
        switch part {
        case .sets: "Sets"
        case .target: plan.target.measure.name
        case .weight: "Weight"
        case .rest: "Rest"
        }
    }

    /// A part's value under its label, saying what it is for as the row does: "3", "10 per
    /// side", "2m 30s", "1.5 mi", "20 lb/side"; where its sets differ, "12, 10, 8" (`variedText`).
    public func value(of part: PlanPart, locale: Locale = .current) -> String {
        if isVariable(part) {
            return variedText(of: part, locale: locale).map { qualified($0, part) }
                ?? at(round: 1).value(of: part, locale: locale)
        }
        return switch part {
        case .sets:
            plan.sets.localized(locale)
        case .target:
            timeParts(of: part, dialed: false, locale: locale)?.text
                ?? qualified(shownTarget.number(locale: locale), .target)
        case .weight:
            qualified(shownWeight?.text(locale: locale) ?? "", .weight)
        case .rest:
            Self.restParts(rest, dialed: false, locale: locale).text
        }
    }

    /// A part's value as a number, the one its text reads: sets, reps or seconds, a distance or
    /// the weight in the unit it shows in, the rest in seconds. A row's digits roll up or down by
    /// it.
    public func amount(of part: PlanPart) -> Double {
        switch part {
        case .sets: Double(plan.sets)
        case .target: shownTarget.shownAmount
        case .weight: shownWeight?.amount ?? 0
        case .rest: Double(rest)
        }
    }

    /// The weight as its open row reads it while a ruler sets it, always one decimal or two,
    /// "25.0 lb", "27.5 lb/side", so its digits keep their count as the ruler turns.
    public func dialedWeight(locale: Locale = .current) -> String {
        qualified(shownWeight?.text(locale: locale, decimals: 1 ... 2) ?? "", .weight)
    }

    /// A part's value in words, for VoiceOver: "3 sets", "10 reps per side", "20 pounds per
    /// side", "30, 35, and 40 pounds".
    public func spokenValue(of part: PlanPart, locale: Locale = .current) -> String {
        switch part {
        case .sets:
            counted(plan.sets, "set", "sets", locale: locale)
        case .target:
            qualified(spokenText(of: .target, locale: locale), .target)
        case .weight:
            qualified(spokenText(of: .weight, locale: locale), .weight, spoken: true)
        case .rest:
            Self.spokenRest(rest, locale: locale)
        }
    }

    /// A rest in its parts: "None", a word in place of a time, "30s", "2m 30s"; with `dialed`,
    /// as an open row reads it while a ruler sets it, both units always, "0m 0s", "0m 30s".
    public static func restParts(
        _ seconds: Int,
        dialed: Bool,
        locale: Locale = .current,
    ) -> TimeParts {
        if dialed {
            return dialedTimeParts(seconds, locale: locale)
        }
        return seconds == 0 ? TimeParts(units: [], words: "None")
            : TimeText.parts(seconds: seconds, locale: locale)
    }

    /// A timed set's time or a rest in its parts, as `value(of:)` reads it, or with `dialed`,
    /// as `dialedValue(of:)` does; nil for sets, reps, a distance, a weight, and a time that is
    /// Variable, which reads as text. A time done one side at a time ends "per side".
    public func timeParts(
        of part: PlanPart,
        dialed: Bool,
        locale: Locale = .current,
    ) -> TimeParts? {
        switch part {
        case .target:
            guard case let .time(seconds) = plan.target, !isVariable(part) else { return nil }
            let time = dialed ? Self.dialedTimeParts(seconds, locale: locale)
                : TimeText.parts(seconds: seconds, locale: locale)
            return exercise.isPerSide ? time.with(words: "per side") : time
        case .rest:
            return Self.restParts(rest, dialed: dialed, locale: locale)
        case .sets, .weight:
            return nil
        }
    }

    /// "None", "30 seconds", "2 minutes, 30 seconds".
    static func spokenRest(_ seconds: Int, locale: Locale) -> String {
        seconds == 0 ? "None" : TimeText.spoken(seconds: seconds, locale: locale)
    }

    /// Moves a part one step up or down: a set or a rep at a time, a time 5 s at a time, a
    /// distance its unit's step (`DistanceUnit.step`), a weight its load's step in the unit it
    /// shows in, which it then keeps (20.4 kg, from 45 lb, goes to 22.5 or 20 kg), and a rest to
    /// the next 15 s mark. It stops at the limits a plan is stored within, a time at 5 s, a
    /// weight at zero, and a rest at none.
    public mutating func step(_ part: PlanPart, by direction: StepDirection) {
        if let stepped = stepped(part, by: direction) {
            plan = stepped
        }
    }

    /// Whether a part can move a step that way, or is at its limit.
    public func canStep(_ part: PlanPart, by direction: StepDirection) -> Bool {
        stepped(part, by: direction) != nil
    }

    /// The range a part's steps stay within and how long one is, in its amount (`amount(of:)`);
    /// nil for the weight of an exercise without one.
    func steps(of part: PlanPart) -> (range: ClosedRange<Double>, step: Double)? {
        switch part {
        case .sets:
            let most = max(PlanLimits.sets.upperBound - setsElsewhere, PlanLimits.sets.lowerBound)
            return ((PlanLimits.sets.lowerBound ... most).asDoubles, 1)
        case .target:
            switch shownTarget {
            case .reps: return (PlanLimits.reps.asDoubles, 1)
            case .time: return (Self.timeRange.asDoubles, Double(Self.timeStep))
            case let .distance(distance): return (distance.unit.range, distance.unit.step)
            }
        case .weight:
            guard let weight = shownWeight, let load = exercise.load, let range = weightRange
            else { return nil }
            return (range, load.step(in: weight.unit))
        case .rest: return (PlanLimits.rest.asDoubles, Double(PlanLimits.restStep))
        }
    }

    private func stepped(_ part: PlanPart, by direction: StepDirection) -> ExercisePlan? {
        guard let (range, step) = steps(of: part) else { return nil }
        let now = amount(of: part)
        let mark = now.nextMark(of: step, by: direction)
        guard let amount = now.stepped(delta: mark - now, within: range) else { return nil }
        var plan = plan
        switch part {
        case .sets: plan.sets = Int(amount)
        case .target:
            plan = plan.measured(in: exercise.distanceUnit)
            switch plan.target {
            case .reps: plan.target = .reps(Int(amount))
            case .time: plan.target = .time(seconds: Int(amount))
            case let .distance(distance):
                plan.target = .distance(Distance(setting: amount, distance.unit))
            }
        case .weight:
            plan = plan.weighed(in: exercise.weightUnit)
            plan.weight?.amount = amount
        case .rest: plan.rest = .byHand(seconds: Int(amount))
        }
        return plan
    }

    /// A timed set's step, and its ruler's tick.
    public static let timeStep = 5

    /// The times its stepper and ruler move within, in seconds: one step up to the last step
    /// under the limit a plan is stored within, 5 s to 99:55.
    public static let timeRange = timeStep ... PlanLimits.seconds.upperBound / timeStep * timeStep

    /// The rests a row's or a superset's stepper and ruler move within, in seconds, none to
    /// 10 min.
    public static let restRange = PlanLimits.rest

    /// Sets a timed set's time, held to `timeRange`; a set of reps keeps its reps.
    public mutating func setTime(_ seconds: Int) {
        guard case .time = plan.target else { return }
        plan.target = .time(seconds: min(
            max(seconds, Self.timeRange.lowerBound),
            Self.timeRange.upperBound,
        ))
    }

    /// Sets the rest by hand, as a step does, which turns Auto off; held to `restRange`.
    public mutating func setRest(_ seconds: Int) {
        plan.rest = .byHand(seconds: Self.heldRest(seconds))
    }

    static func heldRest(_ seconds: Int) -> Int {
        seconds.clamped(to: restRange)
    }

    /// A time as an open row reads it while a ruler sets it, both units always, "0m 45s",
    /// "1m 0s", "0m 0s", so its parts keep their place as it turns, as a weight keeps its ".0".
    static func dialedTimeParts(_ seconds: Int, locale: Locale) -> TimeParts {
        TimeText.parts(seconds: seconds, bothUnits: true, locale: locale)
    }

    /// A time as a ruler's label reads it, as a value does, "30s", "1m", "2m"; empty at a half
    /// minute past the first, whose "17m 30s" ran into the "17m" and "18m" beside it.
    public static func rulerTime(_ seconds: Int, locale: Locale = .current) -> String {
        seconds < 60 || seconds.isMultiple(of: 60)
            ? TimeText.text(seconds: seconds, locale: locale) : ""
    }

    /// A rest as a sentence reads it, "1 min 35 sec" where a value reads "1m 35s", and "no rest"
    /// at none; `spoken`, in words, "1 minute, 35 seconds".
    public static func restInSentence(
        _ seconds: Int,
        spoken: Bool = false,
        locale: Locale = .current,
    ) -> String {
        guard seconds > 0 else { return "no rest" }
        return spoken ? TimeText.spoken(seconds: seconds, locale: locale)
            : TimeText.inSentence(seconds: seconds, locale: locale)
    }

    /// A part's value as its open row reads it while a ruler sets it: a weight, miles, or
    /// kilometers with one decimal, a time or a rest in `dialedTimeParts`' shape; reps and sets as
    /// they read anywhere; each set's so where it is Variable, "30.0, 35.0, 40.0 lb".
    public func dialedValue(of part: PlanPart, locale: Locale = .current) -> String {
        if isVariable(part) {
            return variedText(of: part, dialed: true, locale: locale).map { qualified($0, part) }
                ?? at(round: 1).dialedValue(of: part, locale: locale)
        }
        if part == .weight {
            return dialedWeight(locale: locale)
        }
        if part == .target, case let .distance(distance) = shownTarget {
            return qualified(distance.text(dialed: true, locale: locale), .target)
        }
        return timeParts(of: part, dialed: true, locale: locale)?.text
            ?? value(of: part, locale: locale)
    }

    /// The weights its stepper moves within, in the weight's unit: the limits a plan is stored
    /// within, zero to 1000, a bar's too; nil without a weight.
    public var weightRange: ClosedRange<Double>? {
        guard shownWeight != nil else { return nil }
        return PlanLimits.weight
    }

    /// Sets the weight to an amount in the unit it shows in, held to `weightRange`.
    public mutating func setWeight(_ amount: Double) {
        guard let range = weightRange else { return }
        plan = plan.weighed(in: exercise.weightUnit)
        plan.weight?.amount = amount.clamped(to: range)
    }
}

extension ClosedRange<Int> {
    var asDoubles: ClosedRange<Double> {
        Double(lowerBound) ... Double(upperBound)
    }
}

extension Double {
    /// The next multiple of `step` that way, so a weight off the marks, 27.5 in 5 lb steps,
    /// lands on one (30 or 25) and moves a step from there.
    func nextMark(of step: Double, by direction: StepDirection) -> Double {
        let marks = self / step
        let tolerance = 1e-9
        let index = direction == .up ? (marks + tolerance).rounded(.down) + 1
            : (marks - tolerance).rounded(.up) - 1
        return index * step
    }
}

extension Int {
    /// The next multiple of `step` that way, so a time off the marks, 32 s in 5 s steps, lands
    /// on one (35 or 30) and moves a step from there.
    package func nextMark(of step: Int, by direction: StepDirection) -> Int {
        direction == .up ? (self / step + 1) * step : (self - 1) / step * step
    }

    /// A rest moved to the next 15 s mark that way, so a rest off the marks, a timed set's own
    /// time, lands on one (50 s goes to 60 or 45) and moves by 15 s from there; held to a rest's
    /// limits, nil at the end it moves toward.
    func steppedRest(by direction: StepDirection) -> Int? {
        let mark = nextMark(of: PlanLimits.restStep, by: direction)
        return stepped(delta: mark - self, within: PlanLimits.rest)
    }
}

extension Comparable where Self: AdditiveArithmetic {
    /// The value moved by `delta` and held within `range`, or nil if it's already at the end
    /// `delta` moves toward, so a step never moves the wrong way.
    package func stepped(delta: Self, within range: ClosedRange<Self>) -> Self? {
        let canMove = delta > .zero ? self < range.upperBound
            : delta < .zero && self > range.lowerBound
        return canMove ? (self + delta).clamped(to: range) : nil
    }
}

extension SetTarget {
    /// The number alone for reps, which its label names, and a time or a distance with its unit:
    /// "10", "30s", "1.5 mi".
    func number(locale: Locale) -> String {
        switch self {
        case let .reps(reps): reps.localized(locale)
        case .time, .distance: text(locale: locale)
        }
    }
}
