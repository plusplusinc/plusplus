import Foundation

/// What a set is measured in, carrying only its own value.
public enum SetTarget: Equatable, Sendable {
    case reps(Int)
    case time(seconds: Int)
    case distance(Distance)

    public var measure: Measure {
        switch self {
        case .reps: .reps
        case .time: .time
        case .distance: .distance
        }
    }
}

/// What a loaded exercise holds. An exercise with no load has no weight at all.
public enum Load: Sendable {
    /// One kettlebell, dumbbell, or medicine ball: the weight is that one.
    case single
    /// A dumbbell in each hand: the weight is each one's.
    case pair
    /// A barbell: the weight is the total, bar included.
    case bar

    /// One step of its weight: 5 lb; in kilograms, 2.5 for a bar's plates and 2 for
    /// anything held, the steps their starting weights come in.
    func step(in unit: WeightUnit) -> Double {
        switch (unit, self) {
        case (.pounds, _): 5
        case (.kilograms, .bar): 2.5
        case (.kilograms, .single), (.kilograms, .pair): 2
        }
    }
}

/// The unit a weight was set in. Stored with every weight, so a weight never changes meaning.
public enum WeightUnit: String, CaseIterable, Sendable {
    case pounds = "lb"
    case kilograms = "kg"

    /// The app's unit until someone chooses one: pounds in a US region, kilograms elsewhere.
    public init(region locale: Locale) {
        self = locale.measurementSystem == .us ? .pounds : .kilograms
    }
}

public struct Weight: Equatable, Sendable {
    public var amount: Double
    public var unit: WeightUnit

    public init(_ amount: Double, _ unit: WeightUnit) {
        self.amount = amount
        self.unit = unit
    }

    /// A barbell with nothing on it: 45 lb or 20 kg.
    static func emptyBar(_ unit: WeightUnit) -> Self {
        switch unit {
        case .pounds: Self(45, .pounds)
        case .kilograms: Self(20, .kilograms)
        }
    }
}

/// Where a loaded exercise's weight starts, in each unit: its own value from the kit that unit
/// comes in (dumbbells in 2 kg steps, kettlebells at 8, 12, 16 kg, a medicine ball at 4), not a
/// conversion.
struct StartingWeight: Equatable, Sendable {
    let pounds: Double
    let kilograms: Double

    func weight(in unit: WeightUnit) -> Weight {
        switch unit {
        case .pounds: Weight(pounds, .pounds)
        case .kilograms: Weight(kilograms, .kilograms)
        }
    }
}

/// An exercise's values in a workout: its sets count, their target (reps, time, or distance) and
/// their weight, each one number for every set or one of its own for each (`SetValues`), a ride's
/// heart rate, and the rest after each.
public struct ExercisePlan: Equatable, Sendable {
    public var sets: Int
    /// The Constant target: every set's, unless its values by set are Variable, so only a row's
    /// `plannedNumbers(round:)` says what a set is planned at.
    public var target: SetTarget
    /// The Constant weight. Nil only for an exercise with no load; one that holds a weight always
    /// has one.
    public var weight: Weight?
    // Each measure's are apart, as they are stored, so a number keeps its meaning if the
    // exercise's measure changes.
    public var repsBySet = SetValues<Int>()
    public var secondsBySet = SetValues<Int>()
    /// Amounts in the target distance's unit.
    public var distanceBySet = SetValues<Double>()
    /// Amounts in `weight`'s unit.
    public var weightBySet = SetValues<Double>()
    /// The heart rate to hold, `.neverSet` until someone sets it. Nil only for an exercise that
    /// isn't a ride.
    public var heartRateTarget: HeartRateTarget?
    /// After each set, the last included, which is the way to the next exercise.
    public var rest: Rest

    public init(
        sets: Int,
        target: SetTarget,
        weight: Weight? = nil,
        rest: Rest = .neverSet,
    ) {
        self.sets = sets
        self.target = target
        self.weight = weight
        self.rest = rest
    }

    /// This plan with each value `edited` changed from `base`, and its own values for the rest:
    /// an edit made over a copy, as a ruler's drag in a sheet is, lands on a plan changed
    /// meanwhile without undoing that change.
    public func merging(_ edited: Self, since base: Self) -> Self {
        var merged = self
        if edited.sets != base.sets { merged.sets = edited.sets }
        if edited.target != base.target { merged.target = edited.target }
        if edited.weight != base.weight { merged.weight = edited.weight }
        if edited.repsBySet != base.repsBySet { merged.repsBySet = edited.repsBySet }
        if edited.secondsBySet != base.secondsBySet { merged.secondsBySet = edited.secondsBySet }
        if edited.distanceBySet != base.distanceBySet {
            merged.distanceBySet = edited.distanceBySet
        }
        if edited.weightBySet != base.weightBySet { merged.weightBySet = edited.weightBySet }
        if edited.heartRateTarget != base.heartRateTarget {
            merged.heartRateTarget = edited.heartRateTarget
        }
        if edited.rest != base.rest { merged.rest = edited.rest }
        return merged
    }
}

/// A rest, a row's after each set or a superset's after each round: Auto, following what it is
/// derived from as that changes, as it does until the user sets one; or set by hand, in seconds,
/// 0 for none. Auto keeps the last rest set by hand, so turning it off brings that back.
public enum Rest: Equatable, Sendable {
    /// Derived, keeping the last rest set by hand, nil if never.
    case auto(kept: Int?)
    /// Set by hand. Labeled, since a set count and a rep count are `Int`s too.
    case byHand(seconds: Int)

    /// Auto, never set by hand: where every rest starts.
    public static let neverSet = Self.auto(kept: nil)

    public var isAuto: Bool {
        if case .auto = self {
            true
        } else {
            false
        }
    }

    /// The last rest set by hand: the one in use, or the one Auto keeps; nil if never.
    package var lastByHand: Int? {
        switch self {
        case let .auto(kept): kept
        case let .byHand(seconds): seconds
        }
    }

    /// The seconds it reads, `derived` while it is Auto.
    func seconds(derived: @autoclosure () -> Int) -> Int {
        switch self {
        case .auto: derived()
        case let .byHand(seconds): seconds
        }
    }

    /// Auto turned on, keeping the rest set by hand for later, or off, bringing that back, or,
    /// if there is none, keeping `derived`, the rest it reads now.
    func settingAuto(_ isOn: Bool, derived: @autoclosure () -> Int) -> Self {
        isOn ? .auto(kept: lastByHand) : .byHand(seconds: lastByHand ?? derived())
    }
}

/// A value a plan holds. Its raw value goes over the link to the other device
/// (`WireAction.only`).
public enum PlanPart: String, Sendable {
    case sets
    /// Reps, time, or distance.
    case target
    case weight
    /// After each set.
    case rest
}

extension Exercise {
    /// The parts of a plan this exercise has, in the order its row reads them: weight only with a
    /// load.
    public var planParts: [PlanPart] {
        load == nil ? [.sets, .target] : [.sets, .target, .weight]
    }
}

/// A value a workout row's sheet sets: one of its plan, or, in a superset, the rest after each
/// round, shared with its partners.
public enum SheetPart: Hashable, Sendable {
    case plan(PlanPart)
    /// The heart rate to hold, on a ride.
    case heartRate
    case restAfterRound
}

extension Collection<WorkoutExercise> {
    /// What a rest set by hand on these rows stays put through: "reps", "the time", or "the
    /// distance" where every set has that measure, or those there are, "reps or time".
    public var restChange: String {
        let measures = Set(map(\.plan.target.measure))
        if measures.count > 1 {
            return Measure.allCases.filter(measures.contains).map { $0.name.lowercased() }
                .formatted(.list(type: .or).locale(Locale(identifier: "en_US")))
        }
        return switch measures.first {
        case .reps, nil: "reps"
        case .time: "the time"
        case .distance: "the distance"
        }
    }
}
