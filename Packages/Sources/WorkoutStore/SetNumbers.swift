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

    /// The weight in kilograms, so two units compare; zero for none.
    var kilograms: Double {
        guard let weight else { return 0 }
        return weight.unit == .kilograms ? weight.amount : weight.amount * Weight.kilogramsPerPound
    }

    /// Whether these can stand for a set planned at `planned`: the same measure, reps or time,
    /// and a weight exactly where `planned` has one. The range is the stepper's to keep
    /// (`PlanLimits`): a timed set logged early can be done at 0 s.
    func fits(_ planned: Self) -> Bool {
        target.isTime == planned.target.isTime && (weight == nil) == (planned.weight == nil)
    }

    /// Whether both have no weight, or the same mass in either unit.
    func hasSameWeight(as other: Self) -> Bool {
        guard (weight == nil) == (other.weight == nil) else { return false }
        return abs(kilograms - other.kilograms) <= Weight.sameMass
    }
}

extension Weight {
    static let kilogramsPerPound = 0.45359237

    /// Two masses closer than this, in kilograms, are the same: a unit's conversion never
    /// lands exactly.
    static let sameMass = 0.001
}

extension WorkoutExercise {
    /// The numbers its plan gives each set: the plan's reps or time, and its weight where the
    /// exercise holds one.
    public var plannedNumbers: SetNumbers {
        SetNumbers(target: plan.target, weight: shownWeight)
    }
}
