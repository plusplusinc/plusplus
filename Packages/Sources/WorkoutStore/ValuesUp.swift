import Foundation

/// Which of a set's values went past the same set's the time before, each on its own: more reps
/// at a lower weight is up in reps alone. Equal or lower is not up, and nothing is up against no
/// earlier set. No weight counts as zero, so bodyweight to weighted is up in weight, as a top set
/// reads it (`TopSet`).
public struct ValuesUp: OptionSet, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let weight = Self(rawValue: 1 << 0)
    public static let reps = Self(rawValue: 1 << 1)
    public static let time = Self(rawValue: 1 << 2)
}

extension SetNumbers {
    /// Its values that went past `earlier`'s; weights by mass, so pounds and kilograms compare.
    /// Reps against time, after a Customize, are neither.
    public func valuesUp(from earlier: Self?) -> ValuesUp {
        guard let earlier else { return [] }
        var up: ValuesUp = []
        if kilograms - earlier.kilograms > Weight.sameMass {
            up.insert(.weight)
        }
        if target.isTime == earlier.target.isTime, target.amount > earlier.target.amount {
            up.insert(target.isTime ? .time : .reps)
        }
        return up
    }
}

extension LoggedRound {
    /// Each side's values up from the same side of `earlier`, the round at the same place the
    /// time before, in the order of `sides`; a side `earlier` lacks has none up.
    public func valuesUp(from earlier: Self?) -> [ValuesUp] {
        sides.map { set in
            let before = earlier?.sides.first { $0.side == set.side }
            return set.numbers.valuesUp(from: before?.numbers)
        }
    }
}

extension LoggedExercise {
    /// Each round's sides' values up from the round at the same place in `earlier`, the same
    /// exercise the time before, in the order of `rounds`; a round past `earlier`'s last has
    /// none up.
    public func valuesUp(from earlier: Self?) -> [[ValuesUp]] {
        let before = earlier?.rounds ?? []
        return rounds.enumerated().map { place, round in
            round.valuesUp(from: before.indices.contains(place) ? before[place] : nil)
        }
    }
}
