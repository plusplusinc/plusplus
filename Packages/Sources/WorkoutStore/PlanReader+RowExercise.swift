import Foundation

// Which exercise a row is, once its numbers are known too.

extension RowBuilder {
    /// "Row 500 m" and "Row 10 min" are the machine, and "Bike 10 miles" goes somewhere.
    mutating func settleGroundCovered() {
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

    func newExercise(named name: String) -> CreatedExercise {
        let words = Set(ExerciseNames.words(name))
        let isStretch = !words.isDisjoint(with: ["stretch", "mobility", "pose"])
        let measure: Measure = switch said.amounts.first {
        case .time: .time
        case .distance: .distance
        case .reps where Self.isHeld(words) && !said.saysReps: .time
        case .reps: .reps
        case .most, nil: Self.isHeld(words) ? .time : .reps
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
    static func sentenceCased(_ name: String) -> String {
        let isShouted = name.count > 5 && name == name.uppercased()
        let words = name.split(separator: " ").map { word in
            let isInitials = word.count <= 4 && word == word.uppercased() && !isShouted
            let isName = properNouns.contains(word.lowercased())
            return isInitials ? String(word) : isName ? word.capitalized : word.lowercased()
        }
        return ExerciseList.createdName(from: words.joined(separator: " "))
    }

    static let properNouns: Set<String> = [
        "romanian", "bulgarian", "turkish", "russian", "nordic", "arnold", "pallof", "zercher",
        "copenhagen", "pendlay", "smith", "jefferson", "meadows", "kroc", "cossack", "spanish",
    ]

    static func isHeld(_ words: Set<String>) -> Bool {
        !words.isDisjoint(with: ["hold", "plank", "hang", "stretch", "pose", "carry", "sit"])
            && words.isDisjoint(with: ["up", "ups"])
    }

    /// The kit its name says it uses, so a weight has something to go on.
    func equipment(for words: Set<String>) -> Set<Equipment> {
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
    static let barLifts: Set<String> = [
        "squat", "deadlift", "thrust", "clean", "snatch", "bench", "thruster", "morning",
        "crusher", "skullcrusher", "jerk",
    ]

    var weightUnit: WeightUnit {
        said.unit ?? unit
    }

    /// Another exercise, where the weight says the first can't be meant: a pair, or less than an
    /// empty bar, on a barbell lift; more than anyone holds in each hand, on a dumbbell one.
    mutating func exerciseByWeight(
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
}
