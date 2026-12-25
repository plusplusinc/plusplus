import Foundation

// A line of a plan as the few things that matter in one: numbers with what they count, the
// signs between them, and words.

/// A number and what it counts: "8–12 reps", "45 lb", "1:30", "5+".
struct Quantity: Equatable {
    enum Unit: Equatable {
        case none
        case sets
        case reps
        case seconds
        case percent
        case weight(WeightUnit)
        case distance(DistanceUnit)
        case yards
        /// "40s": seconds after an x, a pair of dumbbells after the reps.
        case plural
    }

    var value: Double
    /// The far end of a range.
    var through: Double?
    var unit = Unit.none
    /// "5+": as many as you can past it.
    var isOpen = false

    var whole: Int {
        Int(min(value, 100_000).rounded())
    }

    var wholeThrough: Int? {
        through.map { Int(min($0, 100_000).rounded()) }
    }
}

struct Token: Equatable {
    enum Kind: Equatable {
        case quantity(Quantity)
        /// An x, or "by".
        case by
        /// "@", "at", "with".
        case at
        case comma
        case slash
        case plus
        case open
        case close
        /// A colon, a spaced dash, a full stop, a column.
        case stop
        case perSide
        case each
        case rest
        /// "max", "to failure".
        case most
        /// "RPE 8", "2 RIR", "tempo 3010": kept as words.
        case effort
        case word
    }

    var kind: Kind
    var text: String

    var quantity: Quantity? {
        if case let .quantity(quantity) = kind { quantity } else { nil }
    }
}

extension Quantity {
    mutating func scale(by factor: Double) {
        value *= factor
        through = through.map { $0 * factor }
    }

    /// Takes `word` as the unit, if it is one. A bare "m" is minutes up to 24 and meters from 25:
    /// nobody runs 5 m or planks for 400 minutes.
    mutating func setUnit(_ word: String, isAttached: Bool) -> Bool {
        // The British spelling too.
        let word = word.replacing("etre", with: "eter")
        if ["s", "k"].contains(word), isAttached {
            unit = word == "s" ? .plural : .distance(.kilometers)
        } else if Self.minutes.contains(word) || word == "m" && value < 25 {
            scale(by: 60)
            unit = .seconds
        } else if Self.hours.contains(word) {
            scale(by: 3600)
            unit = .seconds
        } else if ["ft", "feet"].contains(word) {
            scale(by: 1 / 3)
            unit = .yards
        } else if let known = Self.units.first(where: { $0.words.contains(word) }) {
            unit = known.unit
        } else {
            return false
        }
        return true
    }

    private static let minutes: Set<String> = ["min", "mins", "minute", "minutes"]
    private static let hours: Set<String> = ["h", "hr", "hrs", "hour", "hours"]

    private static let units: [(unit: Unit, words: Set<String>)] = [
        (.sets, ["set", "sets", "round", "rounds", "times", "trips"]),
        (.reps, ["rep", "reps", "repetitions", "repititions"]),
        (.seconds, ["s", "sec", "secs", "second", "seconds"]),
        (.distance(.meters), ["m", "meter", "meters", "mtr"]),
        (.distance(.kilometers), ["km", "kms", "kilometer", "kilometers"]),
        (.distance(.miles), ["mi", "mile", "miles"]),
        (.yards, ["yd", "yds", "yard", "yards"]),
        (.weight(.pounds), ["lb", "lbs", "pound", "pounds"]),
        (.weight(.kilograms), ["kg", "kgs", "kilo", "kilos", "kilogram", "kilograms"]),
    ]
}

extension Character {
    var isASCIIDigit: Bool {
        isASCII && isNumber
    }
}
