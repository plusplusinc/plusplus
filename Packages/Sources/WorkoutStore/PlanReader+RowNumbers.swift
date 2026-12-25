import Foundation

// A row's sets and weights, held to what its exercise and the app take.

extension RowBuilder {
    // MARK: Its amounts

    /// What was written, as this exercise takes it: seconds for something held, half of a count
    /// of both legs' steps.
    mutating func amounts(for exercise: Exercise) -> [Amount] {
        var amounts = said.amounts
        if exercise.settings.measure == .time, Self.isHeld(Set(ExerciseNames.words(exercise.name))),
           !said.saysReps, amounts.contains(where: \.isReps)
        {
            amounts = amounts.map(\.asSeconds)
            notices.append(.takenAsSeconds)
        }
        if said.isTurned, case let .reps(sets, _)? = amounts.first, amounts.count == 1,
           let reps = said.sets, reps >= 12 && sets <= 6 || reps >= 8 && sets <= 5 && reps > sets
        {
            let isSure = reps >= 12
            if isSure || exercise.load != .bar {
                draft.reading.sets = sets
                amounts = [.reps(reps)]
                notices.append(.turnedAround(sets: sets, reps: reps))
            }
        }
        if exercise.isPerSide, !said.isPerSide, amounts.count == 1,
           exercise.tags.movement == .lunge,
           case let .reps(total, nil)? = amounts.first, total >= 16, total.isMultiple(of: 2)
        {
            amounts = [.reps(total / 2)]
            notices.append(.halved(total))
        }
        if said.isPerSide, !exercise.isPerSide {
            notices.append(.bothSides)
        }
        return amounts
    }

    /// An exercise that can hold the amounts, or can't.
    struct Measured {
        var exercise: Exercise
        var customized: Customization?
        var fits = true
    }

    /// `exercise`, its measure changed if it has to be to hold `amounts`, and whether it can.
    mutating func measured(
        _ exercise: Exercise,
        for amounts: [Amount],
        isCreated: Bool,
    ) -> Measured {
        guard let measure = amounts.lazy.compactMap(\.measure).first,
              measure != exercise.settings.measure
        else { return Measured(exercise: exercise) }
        // Not one of the built-ins, or one that covers ground: the rule Customize goes by.
        let offered = ExerciseList.builtIn.measures(for: exercise.id)
        guard !isCreated, let shipped = Exercise.builtIn(id: exercise.id), offered.contains(measure)
        else {
            notices.append(.amountLeftOut(amounts.map(\.text).joined(separator: ", ")))
            return Measured(exercise: exercise, fits: false)
        }
        var settings = exercise.settings
        settings.measure = measure
        let change = Customization(of: shipped, to: settings)
        notices.append(.changesMeasure(measure))
        return Measured(
            exercise: Exercise(builtIn: shipped, customized: change),
            customized: change,
        )
    }

    mutating func setAmounts(
        _ amounts: [Amount],
        of exercise: Exercise,
        in plan: inout ExercisePlan,
    ) {
        let known = amounts.filter { $0 != .most }
        let each = max(known.count, said.weights.count)
        if let sets = said.sets {
            plan.sets = held(sets, to: PlanLimits.sets)
            if let through = said.setsThrough {
                notices.append(.range(low: sets, high: through, .sets))
            }
        } else if each > 1 {
            plan.sets = held(each, to: PlanLimits.sets)
        } else if !amounts.isEmpty {
            plan.sets = 1
            if exercise.settings.measure == .reps, !said.isSetBySet { notices.append(.oneSet) }
        }
        if amounts.contains(.most) {
            notices.append(.words("as many as you can"))
        }
        guard let first = known.first else {
            notices.append(.usualAmount)
            return
        }
        plan.target = target(of: first)
        if let (low, high) = known.lazy.compactMap(\.range).first {
            notices.append(.range(low: low, high: high, .target))
        }
        if known.count > 1, Set(known.map(\.number)).count > 1 {
            setTargets(known, in: &plan)
        }
    }

    /// Each set at its own amount.
    private mutating func setTargets(_ amounts: [Amount], in plan: inout ExercisePlan) {
        var reps: [Int] = [], seconds: [Int] = [], distances: [Double] = []
        for amount in amounts.prefix(plan.sets) {
            switch target(of: amount) {
            case let .reps(count): reps.append(count)
            case let .time(time): seconds.append(time)
            case let .distance(far): distances.append(far.amount)
            }
        }
        plan.repsBySet = .each(reps)
        plan.secondsBySet = .each(seconds)
        plan.distanceBySet = .each(distances)
    }

    mutating func target(of amount: Amount) -> SetTarget {
        switch amount {
        case let .reps(reps, _): .reps(held(reps, to: PlanLimits.reps))
        case let .time(seconds, _): .time(seconds: held(seconds, to: PlanLimits.seconds))
        case let .distance(distance):
            .distance(Distance(held(distance.amount, to: distance.unit.range), distance.unit))
        case .most: .reps(PlanLimits.reps.lowerBound)
        }
    }

    // MARK: Its weight

    mutating func setWeights(of exercise: Exercise, in plan: inout ExercisePlan) {
        guard let first = said.weights.first else {
            if exercise.load != nil { notices.append(.startingWeight) }
            return
        }
        guard let load = exercise.load else {
            let written = said.weights.map { Quantity(value: $0).text }.joined(separator: ", ")
            notices.append(.weightLeftOut("\(written) \(weightUnit.rawValue)"))
            notices.removeAll { if case .takenAsWeight = $0 { true } else { false } }
            return
        }
        usesAssumedUnit = said.unit == nil
        let amounts = said.weights.map { held($0, to: PlanLimits.weight) }
        plan.weight = Weight(held(first, to: PlanLimits.weight), weightUnit)
        if load == .pair, !said.isEach, (amounts.max() ?? 0) >= (weightUnit == .pounds ? 70 : 32) {
            notices.append(.eachHand(amounts.max() ?? 0))
        }
        if amounts.count > 1, Set(amounts).count > 1 {
            plan.weightBySet = .each(Array(amounts.prefix(plan.sets)))
        }
    }

    /// `value` within `limits`, saying so where it wasn't.
    mutating func held<Value: Comparable>(
        _ value: Value,
        to limits: ClosedRange<Value>,
    ) -> Value {
        if !limits.contains(value), !notices.contains(.heldToLimit) {
            notices.append(.heldToLimit)
        }
        return value.clamped(to: limits)
    }
}

extension SetValues {
    /// Variable at `values`, or as never set for none.
    static func each(_ values: [Value]) -> Self {
        values.isEmpty ? Self() : Self(isVariable: true, values: values)
    }
}

extension Amount {
    var isReps: Bool {
        if case .reps = self { true } else { false }
    }

    var asSeconds: Self {
        guard case let .reps(number, through) = self else { return self }
        return .time(seconds: number, through: through)
    }

    var measure: Measure? {
        switch self {
        case .reps: .reps
        case .time: .time
        case .distance: .distance
        case .most: nil
        }
    }

    var range: (low: Int, high: Int)? {
        switch self {
        case let .reps(low, high?), let .time(low, high?): (low, high)
        default: nil
        }
    }

    var number: Double {
        switch self {
        case let .reps(number, _), let .time(number, _): Double(number)
        case let .distance(distance): distance.meters
        case .most: 0
        }
    }

    var text: String {
        switch self {
        case let .reps(number, _): "\(number) reps"
        case let .time(seconds, _): "\(seconds) sec"
        case let .distance(distance):
            "\(Quantity(value: distance.amount).text) \(distance.unit.rawValue)"
        case .most: "as many as you can"
        }
    }
}
