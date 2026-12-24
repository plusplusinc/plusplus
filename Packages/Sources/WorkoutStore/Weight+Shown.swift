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
        return Self(amount.landingOnHundredths, unit)
    }

    /// Whether the amount has more than two decimals, as only a conversion gives: it reads to
    /// one, "61.2 kg", where one someone set reads as set, "1.25 kg".
    var isConverted: Bool {
        amount.landingOnHundredths != amount.toHundredths
    }
}

extension Double {
    var toHundredths: Double {
        (self * 100).rounded() / 100
    }

    /// A converted amount within a hair of two decimals as those two, else unrounded, so one
    /// someone set and converted back is the amount it was.
    var landingOnHundredths: Double {
        abs(self - toHundredths) < 1e-6 ? toHundredths : self
    }
}

extension SetNumbers {
    /// The numbers with the weight in `unit` and a distance in `distanceUnit`, each as it is for
    /// nil.
    func shown(in unit: WeightUnit?, _ distanceUnit: DistanceUnit?) -> Self {
        SetNumbers(target: target.shown(in: distanceUnit), weight: weight?.shown(in: unit))
    }

    /// The numbers in the units `exercise` reads in, as they are for nil.
    func shown(as exercise: Exercise?) -> Self {
        shown(in: exercise?.weightUnit, exercise?.distanceUnit)
    }

    /// These with `old`'s weight where it is the same mass, so a change of the reps alone keeps
    /// the weight in the unit it was logged in; and `old`'s distance where it is as far.
    func keepingUnits(of old: Self) -> Self {
        SetNumbers(
            target: target.isSame(as: old.target) ? old.target : target,
            weight: hasSameWeight(as: old) ? old.weight : weight,
        )
    }
}

extension ExercisePlan {
    /// The plan with its weight, and each set's own, in `unit`: what an edit of the weight
    /// starts from. Each stays within what a plan can hold, which is less in pounds.
    func weighed(in unit: WeightUnit?) -> Self {
        guard let weight, let unit, unit != weight.unit else { return self }
        var plan = self
        let amount = { (stored: Double) in
            Weight(stored, weight.unit).shown(in: unit).amount.clamped(to: PlanLimits.weight)
        }
        plan.weight = Weight(amount(weight.amount), unit)
        plan.weightBySet.values = weightBySet.values.map(amount)
        return plan
    }
}

extension Workout {
    /// The workout with each row read in the units `list` has for its exercise now; every weight
    /// and distance as it was stored.
    public func weighed(as list: ExerciseList) -> Self {
        var workout = self
        workout.exercises = exercises.map { row in
            let unit = list.exercise(id: row.exercise.id)?.weightUnit
                ?? list.equipment.appWeightUnit
            let distanceUnit = list.distanceUnit(for: row.exercise.id, logged: row.plan.target)
            return WorkoutExercise(
                id: row.id,
                exercise: row.exercise.weighed(in: unit).measured(in: distanceUnit),
                plan: row.plan,
                supersetID: row.supersetID,
                roundRest: row.roundRest,
            )
        }
        return workout
    }
}
