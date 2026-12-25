/// A weight as a whole number of hundredths of a microgram, the largest unit that both a
/// thousandth of a pound and a gram are a whole number of. Plates in pounds and in kilograms so
/// add up with no rounding: a sum of doubles would make 60.00000000000001 and 60 two weights.
///
/// `Int64`, since `Int` is 32 bits on an Apple Watch built for arm64_32.
struct ExactMass: Hashable, Comparable, Sendable {
    let hundredthsOfMicrograms: Int64

    static let gram = Self(hundredthsOfMicrograms: 100_000_000)
    private static let kilogram = 100_000_000_000.0
    /// 0.45359237 kg, a pound's definition.
    private static let pound = 45_359_237_000.0

    init(hundredthsOfMicrograms: Int64) {
        self.hundredthsOfMicrograms = hundredthsOfMicrograms
    }

    /// Nil for what is no weight anything has: below zero, not a number, or past a hundred
    /// times what a plan can hold.
    init?(_ weight: Weight) {
        guard weight.amount >= 0, weight.amount <= PlanLimits.weight.upperBound * 100 else {
            return nil
        }
        let units = (weight.amount * Self.size(of: weight.unit)).rounded()
        self.init(hundredthsOfMicrograms: Int64(units))
    }

    /// The mass in `unit`. One that is a whole number of the unit's thousandths comes out as the
    /// double its text reads as, so 2.5 is 2.5.
    func weight(in unit: WeightUnit) -> Weight {
        Weight(Double(hundredthsOfMicrograms) / Self.size(of: unit), unit)
    }

    private static func size(of unit: WeightUnit) -> Double {
        switch unit {
        case .pounds: pound
        case .kilograms: kilogram
        }
    }

    /// How far apart the two are, whichever is heavier.
    func distance(to other: Self) -> Self {
        self < other ? other - self : self - other
    }

    static func < (one: Self, other: Self) -> Bool {
        one.hundredthsOfMicrograms < other.hundredthsOfMicrograms
    }

    static func + (one: Self, other: Self) -> Self {
        Self(hundredthsOfMicrograms: one.hundredthsOfMicrograms + other.hundredthsOfMicrograms)
    }

    static func - (one: Self, other: Self) -> Self {
        Self(hundredthsOfMicrograms: one.hundredthsOfMicrograms - other.hundredthsOfMicrograms)
    }

    static func * (mass: Self, count: Int) -> Self {
        Self(hundredthsOfMicrograms: mass.hundredthsOfMicrograms * Int64(count))
    }
}
