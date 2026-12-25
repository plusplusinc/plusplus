import Foundation

/// An exercise as its lines are read, until the whole plan is.
struct RowDraft {
    let line: Int
    let text: String
    var reading: LineReading
    var match: ExerciseNames.Match?
    var notices: [PasteNotice] = []
    /// Shared by the rows of one superset.
    var superset: String?
    var rest: Int?

    /// Whether another line may still say how much.
    var isOpen: Bool {
        reading.amounts.isEmpty || reading.sets == nil || reading.isSetBySet
    }

    /// Takes in a line under this one: what it hadn't said, or one more set.
    mutating func add(_ more: LineReading) {
        if more.isSetBySet || !more.hasScheme && !more.weights.isEmpty && reading.isSetBySet {
            if reading.isSetBySet || !reading.hasScheme {
                reading.amounts += more.amounts
                reading.weights += more.weights
                reading.isSetBySet = true
            } else if reading.weights.isEmpty {
                // "3 x 5" and then what was lifted: the plan stands, the weights are kept.
                reading.weights = more.weights
            }
        } else {
            reading.sets = reading.sets ?? more.sets
            reading.setsThrough = reading.setsThrough ?? more.setsThrough
            if reading.amounts.isEmpty { reading.amounts = more.amounts }
            if reading.weights.isEmpty { reading.weights = more.weights }
            reading.loose = reading.loose ?? more.loose
        }
        reading.unit = reading.unit ?? more.unit
        reading.isEach = reading.isEach || more.isEach
        reading.isPerSide = reading.isPerSide || more.isPerSide
        rest = rest ?? more.rest
        reading.words += ([more.name] + more.words).filter { !$0.isEmpty }
    }
}

/// Makes a draft a row: its exercise, and a plan that exercise can hold.
struct RowBuilder {
    let names: ExerciseNames
    /// For a weight with no unit.
    let unit: WeightUnit
    var draft: RowDraft
    var notices: [PasteNotice]
    private(set) var usesAssumedUnit = false

    init(_ draft: RowDraft, names: ExerciseNames, unit: WeightUnit) {
        self.draft = draft
        self.names = names
        self.unit = unit
        notices = draft.notices
    }

    private var said: LineReading {
        draft.reading
    }

    mutating func row() -> PastedRow {
        settleLooseNumbers()
        settleGroundCovered()
        var created: CreatedExercise?
        var exercise: Exercise
        switch draft.match {
        case let .same(known): exercise = known
        case let .likely(known):
            exercise = known
            notices.append(.likelyName(said: said.name))
        case nil:
            let new = newExercise(named: said.name)
            created = new
            exercise = Exercise(created: new)
            notices.append(.newExercise)
        }
        if created == nil, let better = exerciseByWeight(exercise) {
            exercise = better.exercise
            created = better.created
        }
        let amounts = amounts(for: exercise)
        let measured = measured(exercise, for: amounts, isCreated: created != nil)
        exercise = measured.exercise
        // The app's unit goes with the plan's, so a weight reads as it was written.
        var plan = exercise.defaultPlan(in: said.unit ?? unit)
        setAmounts(measured.fits ? amounts : [], of: exercise, in: &plan)
        setWeights(of: exercise, in: &plan)
        if let rest = draft.rest {
            plan.rest = .byHand(seconds: held(rest, to: PlanLimits.rest))
        }
        if !said.words.isEmpty {
            notices.append(.words(said.words.joined(separator: "; ")))
        }
        return PastedRow(
            line: draft.line,
            text: draft.text,
            row: WorkoutExercise(exercise: exercise, plan: plan),
            created: created,
            customized: measured.customized,
            notices: notices,
        )
    }

    // MARK: Numbers with nothing to say what they are

    /// The reps before a name, "10 push-ups", and a number left at the end, "bench 3x5 135".
    private mutating func settleLooseNumbers() {
        if let leading = said.leading {
            if said.amounts.isEmpty {
                draft.reading.amounts = [.reps(leading)]
            } else if said.weights.isEmpty {
                draft.reading.loose = said.loose ?? Double(leading)
            }
            draft.reading.leading = nil
        }
        guard let loose = said.loose else { return }
        if said.amounts.isEmpty, said.sets == nil, loose < 20 {
            draft.reading.amounts = [.reps(Int(loose))]
        } else if said.weights.isEmpty {
            draft.reading.weights = [loose]
            notices.append(.takenAsWeight(loose))
        } else if said.weights != [loose] {
            draft.reading.words.append(Quantity(value: loose).text)
        } else {
            notices.append(.takenAsWeight(loose))
        }
        draft.reading.loose = nil
    }

    // MARK: Its exercise

    /// "Row 500 m" and "Row 10 min" are the machine, and "Bike 10 miles" goes somewhere.
    private mutating func settleGroundCovered() {
        let isRow = draft.match?.exercise.id == "barbell-row"
        let isRide = draft.match?.exercise.id == "stationary-bike-ride"
        let id: String? = switch said.amounts.first {
        case .distance where isRow: "rowing"
        case let .time(seconds, _) where isRow && seconds >= 60: "rowing"
        case .distance where isRide: "cycling"
        default: nil
        }
        if let exercise = id.flatMap(names.exercise(id:)) {
            draft.match = .likely(exercise)
        }
    }

    private func newExercise(named name: String) -> CreatedExercise {
        let words = Set(ExerciseNames.words(name))
        let isStretch = !words.isDisjoint(with: ["stretch", "mobility", "pose"])
        let measure: Measure = switch said.amounts.first {
        case .time: .time
        case .distance: .distance
        case .reps where Self.isHeld(words) && !said.saysReps: .time
        case .reps, .most, nil: Self.isHeld(words) ? .time : .reps
        }
        return CreatedExercise(
            name: Self.sentenceCased(name),
            muscleGroups: [],
            equipment: equipment(for: words),
            kind: isStretch ? .mobility : .strength,
            measure: measure,
            isPerSide: said.isPerSide || words.contains("one")
                && !words.isDisjoint(with: ["arm", "leg", "hand"]),
        )
    }

    /// As the app writes its own names, "Hip thrust": "Hip Thrust" and "HIP THRUST" lose their
    /// capitals, and "RDL" and "T-bar" keep them.
    private static func sentenceCased(_ name: String) -> String {
        let isShouted = name.count > 5 && name == name.uppercased()
        let words = name.split(separator: " ").map { word in
            let isInitials = word.count <= 4 && word == word.uppercased() && !isShouted
            let isName = properNouns.contains(word.lowercased())
            return isInitials ? String(word) : isName ? word.capitalized : word.lowercased()
        }
        return ExerciseList.createdName(from: words.joined(separator: " "))
    }

    private static let properNouns: Set<String> = [
        "romanian", "bulgarian", "turkish", "russian", "nordic", "arnold", "pallof", "zercher",
        "copenhagen", "pendlay", "smith", "jefferson", "meadows", "kroc", "cossack", "spanish",
    ]

    private static func isHeld(_ words: Set<String>) -> Bool {
        !words.isDisjoint(with: ["hold", "plank", "hang", "stretch", "pose", "carry", "sit"])
            && words.isDisjoint(with: ["up", "ups"])
    }

    /// The kit its name says it uses, so a weight has something to go on.
    private func equipment(for words: Set<String>) -> Set<Equipment> {
        var kit = Set(ExerciseNames.gear.filter { words.contains($0.key) }.values)
        if words.isSuperset(of: ["medicine", "ball"]) { kit.insert(.medicineBall) }
        if kit.isEmpty, said.isEach, !said.weights.isEmpty { kit.insert(.dumbbells) }
        let isOnBar = !words.isDisjoint(with: Self.barLifts)
            && words.isDisjoint(with: ["machine", "cable", "smith", "band"])
        if kit.isEmpty, isOnBar, (said.weights.max() ?? 0) >= Weight.emptyBar(weightUnit).amount {
            kit.insert(.barbell)
        }
        return kit
    }

    /// Words for lifts done with a bar, where the weight is a bar's too.
    private static let barLifts: Set<String> = [
        "squat", "deadlift", "thrust", "clean", "snatch", "bench", "thruster", "morning",
        "crusher", "skullcrusher", "jerk",
    ]

    private var weightUnit: WeightUnit {
        said.unit ?? unit
    }

    /// Another exercise, where the weight says the first can't be meant: a pair, or less than an
    /// empty bar, on a barbell lift; more than anyone holds in each hand, on a dumbbell one.
    private mutating func exerciseByWeight(
        _ exercise: Exercise,
    ) -> (exercise: Exercise, created: CreatedExercise?)? {
        guard let heaviest = said.weights.max(), let lightest = said.weights.min() else {
            return nil
        }
        let words = ExerciseNames.words(said.name)
        if exercise.load == .bar, !words.contains("barbell"),
           said.isEach || heaviest < Weight.emptyBar(weightUnit).amount,
           let twin = ExerciseNames.dumbbellTwin[exercise.id].flatMap(names.exercise(id:))
        {
            let likely = PasteNotice.likelyName(said: said.name)
            notices.removeAll { $0 == likely }
            notices.append(.fromWeight(said: said.name))
            return (twin, nil)
        }
        let heavy = weightUnit == .pounds ? 110.0 : 50
        if exercise.load == .pair, !said.isEach, lightest >= heavy, !words.contains("dumbbell") {
            notices.append(.fromWeight(said: said.name))
            if let lift = ExerciseNames.dumbbellTwin.first(where: { $0.value == exercise.id }),
               exercise.id != "romanian-deadlift", let bar = names.exercise(id: lift.key)
            {
                return (bar, nil)
            }
            let new = newExercise(named: "Barbell \(exercise.name)")
            notices.append(.newExercise)
            return (Exercise(created: new), new)
        }
        return nil
    }

    // MARK: Its amounts

    /// What was written, as this exercise takes it: seconds for something held, half of a count
    /// of both legs' steps.
    private mutating func amounts(for exercise: Exercise) -> [Amount] {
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

    /// `exercise`, its measure changed if it has to be to hold `amounts`, and whether it can.
    private mutating func measured(
        _ exercise: Exercise,
        for amounts: [Amount],
        isCreated: Bool,
    ) -> (exercise: Exercise, customized: Customization?, fits: Bool) {
        guard let measure = amounts.lazy.compactMap(\.measure).first,
              measure != exercise.settings.measure
        else { return (exercise, nil, true) }
        // Not one of the built-ins, or one that covers ground: the rule Customize goes by.
        let offered = ExerciseList.builtIn.measures(for: exercise.id)
        guard !isCreated, let shipped = Exercise.builtIn(id: exercise.id), offered.contains(measure)
        else {
            notices.append(.amountLeftOut(amounts.map(\.text).joined(separator: ", ")))
            return (exercise, nil, false)
        }
        var settings = exercise.settings
        settings.measure = measure
        let change = Customization(of: shipped, to: settings)
        notices.append(.changesMeasure(measure))
        return (Exercise(builtIn: shipped, customized: change), change, true)
    }

    private mutating func setAmounts(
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
        guard known.count > 1, Set(known.map(\.number)).count > 1 else { return }
        var targets: [SetTarget] = []
        for amount in known.prefix(plan.sets) {
            targets.append(target(of: amount))
        }
        plan.repsBySet = .each(targets.compactMap { if case let .reps(n) = $0 { n } else { nil } })
        plan.secondsBySet = .each(
            targets.compactMap { if case let .time(n) = $0 { n } else { nil } },
        )
        plan.distanceBySet = .each(
            targets.compactMap { if case let .distance(far) = $0 { far.amount } else { nil } },
        )
    }

    private mutating func target(of amount: Amount) -> SetTarget {
        switch amount {
        case let .reps(reps, _): .reps(held(reps, to: PlanLimits.reps))
        case let .time(seconds, _): .time(seconds: held(seconds, to: PlanLimits.seconds))
        case let .distance(distance):
            .distance(Distance(held(distance.amount, to: distance.unit.range), distance.unit))
        case .most: .reps(PlanLimits.reps.lowerBound)
        }
    }

    // MARK: Its weight

    private mutating func setWeights(of exercise: Exercise, in plan: inout ExercisePlan) {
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
    private mutating func held<Value: Comparable>(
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
    fileprivate static func each(_ values: [Value]) -> Self {
        values.isEmpty ? Self() : Self(isVariable: true, values: values)
    }
}

extension Amount {
    fileprivate var isReps: Bool {
        if case .reps = self { true } else { false }
    }

    fileprivate var asSeconds: Self {
        guard case let .reps(number, through) = self else { return self }
        return .time(seconds: number, through: through)
    }

    fileprivate var measure: Measure? {
        switch self {
        case .reps: .reps
        case .time: .time
        case .distance: .distance
        case .most: nil
        }
    }

    fileprivate var range: (low: Int, high: Int)? {
        switch self {
        case let .reps(low, high?), let .time(low, high?): (low, high)
        default: nil
        }
    }

    fileprivate var number: Double {
        switch self {
        case let .reps(number, _), let .time(number, _): Double(number)
        case let .distance(distance): distance.meters
        case .most: 0
        }
    }

    fileprivate var text: String {
        switch self {
        case let .reps(number, _): "\(number) reps"
        case let .time(seconds, _): "\(seconds) sec"
        case let .distance(distance):
            "\(Quantity(value: distance.amount).text) \(distance.unit.rawValue)"
        case .most: "as many as you can"
        }
    }
}
