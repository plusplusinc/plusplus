import Foundation

/// The unit a distance was set in. Stored with every distance, so one never changes meaning.
/// Which one an exercise reads in is `Course.unit(app:)`'s to say.
public enum DistanceUnit: String, CaseIterable, Sendable {
    case miles = "mi"
    case kilometers = "km"
    case meters = "m"

    /// One step, and its ruler's tick: a tenth of a mile or a kilometer, or 50 m.
    public var step: Double {
        switch self {
        case .miles, .kilometers: 0.1
        case .meters: 50
        }
    }

    /// The distances a set can be planned at, from one step.
    public var range: ClosedRange<Double> {
        switch self {
        case .miles: step ... 200
        case .kilometers: step ... 300
        case .meters: step ... 50000
        }
    }

    /// The distances read as someone's own, 10 m to 400 km in any unit: past both ends of every
    /// `range`, so one set at an end still counts read in another unit.
    var readable: ClosedRange<Double> {
        10 / metersEach ... 400_000 / metersEach
    }

    /// The decimals a distance reads with; `dialed`, those it keeps while a ruler sets it, so its
    /// digits keep their count as the ruler turns.
    fileprivate func decimals(dialed: Bool) -> ClosedRange<Int> {
        self == .meters ? 0 ... 0 : dialed ? 1 ... 2 : 0 ... 2
    }

    fileprivate var length: UnitLength {
        switch self {
        case .miles: .miles
        case .kilometers: .kilometers
        case .meters: .meters
        }
    }

    fileprivate var metersEach: Double {
        switch self {
        case .miles: 1609.344
        case .kilometers: 1000
        case .meters: 1
        }
    }
}

/// How far a set goes.
public struct Distance: Equatable, Sendable {
    public var amount: Double
    public var unit: DistanceUnit

    public init(_ amount: Double, _ unit: DistanceUnit) {
        self.amount = amount
        self.unit = unit
    }

    /// `amount` as a ruler or a step sets it: held to the unit's range, and with none of a
    /// tenth's floating point, 0.30000000000000004.
    init(setting amount: Double, _ unit: DistanceUnit) {
        self.init(amount.toHundredths.clamped(to: unit.range), unit)
    }

    /// Two units compare by it.
    var meters: Double {
        amount * unit.metersEach
    }

    /// The same distance in `unit`; as it is for nil, or already in it. Unrounded, but within a
    /// hair of two decimals it lands on them, so one converted back is the amount it was.
    func shown(in unit: DistanceUnit?) -> Self {
        guard let unit, unit != self.unit else { return self }
        return Self((meters / unit.metersEach).landingOnHundredths, unit)
    }

    /// The next mark of its unit's step that way, held to its range; nil at the end it moves
    /// toward.
    func stepped(by direction: StepDirection) -> Self? {
        let mark = amount.nextMark(of: unit.step, by: direction)
        return amount.stepped(delta: mark - amount, within: unit.range)
            .map { Self(setting: $0, unit) }
    }
}

extension Distance {
    /// The number alone: "1.5", "3.11", "2,000"; with `dialed`, "1.0".
    func number(dialed: Bool = false, locale: Locale) -> String {
        amount.formatted(
            .number.precision(.fractionLength(unit.decimals(dialed: dialed))).locale(locale),
        )
    }

    /// As the system writes a length in its own unit: "1.5 mi", "5 km", "500 m"; with `dialed`,
    /// "1.0 mi". Joined by a no-break space.
    func text(dialed: Bool = false, locale: Locale) -> String {
        formatted(width: .abbreviated, dialed: dialed, locale: locale)
            .replacing(" ", with: noBreakSpace)
    }

    /// The same in words, for VoiceOver: "1 mile", "1.5 miles", "500 meters".
    func spokenText(locale: Locale) -> String {
        formatted(width: .wide, dialed: false, locale: locale)
    }

    /// `usage: .asProvided` keeps the distance's own unit: the default converts to the region's.
    private func formatted(
        width: Measurement<UnitLength>.FormatStyle.UnitWidth,
        dialed: Bool,
        locale: Locale,
    ) -> String {
        Measurement(value: amount, unit: unit.length).formatted(.measurement(
            width: width,
            usage: .asProvided,
            numberFormatStyle: .number.precision(.fractionLength(unit.decimals(dialed: dialed))),
        ).locale(locale))
    }
}

// A distance reads in the unit its exercise does now (`Exercise.distanceUnit`), as a weight does:
// what is stored keeps the unit it was set or logged in until an edit of the distance itself.

extension SetTarget {
    /// The target with a distance in `unit`; any other as it is.
    func shown(in unit: DistanceUnit?) -> Self {
        guard case let .distance(distance) = self else { return self }
        return .distance(distance.shown(in: unit))
    }

    /// A distance's unit; nil for any other.
    var distanceUnit: DistanceUnit? {
        if case let .distance(distance) = self {
            distance.unit
        } else {
            nil
        }
    }

    /// Whether both are as many reps, as long, or as far in either unit.
    func isSame(as other: Self) -> Bool {
        measure == other.measure && amount == other.amount
    }

    /// The number it reads as: reps, seconds, or a distance in its own unit.
    var shownAmount: Double {
        if case let .distance(distance) = self {
            distance.amount
        } else {
            Double(amount)
        }
    }
}

extension ExercisePlan {
    /// The plan with its distance, and each set's own, in `unit`: what an edit of the distance
    /// starts from. Each stays within what a plan can hold, as `weighed(in:)`'s do.
    func measured(in unit: DistanceUnit?) -> Self {
        guard case let .distance(distance) = target, let unit, unit != distance.unit
        else { return self }
        var plan = self
        let amount = { (stored: Double) in
            Distance(stored, distance.unit).shown(in: unit).amount.clamped(to: unit.readable)
        }
        plan.target = .distance(Distance(amount(distance.amount), unit))
        plan.distanceBySet.values = distanceBySet.values.map(amount)
        return plan
    }
}
