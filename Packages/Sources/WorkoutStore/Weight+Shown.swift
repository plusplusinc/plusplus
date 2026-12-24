import Foundation

// A weight reads in the unit chosen for it now: the one its equipment is set to, else the app's
// (`EquipmentList.weightUnit(of:)`), which its exercise carries (`Exercise.weightUnit`). What is
// stored keeps the unit it was set or logged in and is never rewritten by a change of unit: 135 lb
// reads 61.2 kg, and 135 lb again once the unit is back. Only an edit of the weight itself stores
// it in the unit it was edited in.

extension WeightUnit {
    /// "Pounds", "Kilograms".
    public var name: String {
        switch self {
        case .pounds: String(localized: "Pounds")
        case .kilograms: String(localized: "Kilograms")
        }
    }
}

extension Weight {
    /// The same mass in `unit`; as it is for nil, or already in it. Unrounded, so it is the same
    /// mass still, and one converted back lands on the amount it was.
    func shown(in unit: WeightUnit?) -> Self {
        guard let unit, unit != self.unit else { return self }
        let amount = unit == .kilograms ? kilograms : amount / Self.kilogramsPerPound
        let entered = (amount * 100).rounded() / 100
        return Self(abs(amount - entered) < Self.enteredTolerance ? entered : amount, unit)
    }

    /// Whether the amount has more than two decimals, as only a conversion gives: it reads to
    /// one, "61.2 kg", where one someone set reads as set, "1.25 kg".
    var isConverted: Bool {
        abs(amount * 100 - (amount * 100).rounded()) > Self.enteredTolerance * 100
    }

    private static let enteredTolerance = 1e-6
}

extension SetNumbers {
    /// The numbers with the weight in `unit`, as it is for nil.
    func shown(in unit: WeightUnit?) -> Self {
        SetNumbers(target: target, weight: weight?.shown(in: unit))
    }

    /// These with `old`'s weight where it is the same mass, so a change of the reps alone keeps
    /// the weight in the unit it was logged in.
    func keepingWeight(of old: Self) -> Self {
        hasSameWeight(as: old) ? SetNumbers(target: target, weight: old.weight) : self
    }
}

extension ExercisePlan {
    /// The plan with its weight, and each set's own, in `unit`: what an edit of the weight
    /// starts from. A set's own stays within what a plan can hold.
    func weighed(in unit: WeightUnit?) -> Self {
        guard let weight, let unit, unit != weight.unit else { return self }
        var plan = self
        plan.weight = weight.shown(in: unit)
        plan.weightBySet.values = weightBySet.values.map {
            Weight($0, weight.unit).shown(in: unit).amount.clamped(to: PlanLimits.weight)
        }
        return plan
    }
}
