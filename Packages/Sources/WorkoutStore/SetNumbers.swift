import Foundation

/// A set's numbers: its reps or time, and a weight where the exercise holds one. Planned, as a
/// row's plan gives them, or as done.
public struct SetNumbers: Equatable, Sendable {
    public var target: SetTarget
    /// Nil for an exercise with no load.
    public var weight: Weight?

    public init(target: SetTarget, weight: Weight?) {
        self.target = target
        self.weight = weight
    }

    /// Whether these can stand for a set planned at `planned`: the same measure, reps or time,
    /// and a weight exactly where `planned` has one. The range is the stepper's to keep
    /// (`PlanLimits`): a timed set logged early can be done at 0 s.
    func fits(_ planned: Self) -> Bool {
        target.isTime == planned.target.isTime && (weight == nil) == (planned.weight == nil)
    }

    /// These with `part` as `other` has it: its reps or time, or its weight.
    func taking(_ part: PlanPart?, from other: Self) -> Self {
        Self(
            target: part == .target ? other.target : target,
            weight: part == .weight ? other.weight : weight,
        )
    }

    /// Whether both have no weight, or the same mass in either unit.
    func hasSameWeight(as other: Self) -> Bool {
        switch (weight, other.weight) {
        case (nil, nil): true
        case let (one?, another?): one.isSameMass(as: another)
        default: false
        }
    }
}

extension Weight {
    static let kilogramsPerPound = 0.45359237

    /// Two masses closer than this, in kilograms, are the same: a unit's conversion never
    /// lands exactly.
    static let sameMass = 0.001

    /// The mass in kilograms, so two units compare.
    var kilograms: Double {
        unit == .kilograms ? amount : amount * Self.kilogramsPerPound
    }

    func isSameMass(as other: Self) -> Bool {
        abs(kilograms - other.kilograms) <= Self.sameMass
    }
}
