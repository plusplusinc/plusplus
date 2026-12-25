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
    var usesAssumedUnit = false

    init(_ draft: RowDraft, names: ExerciseNames, unit: WeightUnit) {
        self.draft = draft
        self.names = names
        self.unit = unit
        notices = draft.notices
    }

    var said: LineReading {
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
    mutating func settleLooseNumbers() {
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
}
