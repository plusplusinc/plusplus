/// What `PlanReader` made of a plan someone pasted: the workouts it read, and every line it left
/// out. A value to show and check before anything is saved; it writes nothing itself.
public struct PastedPlan: Equatable, Sendable {
    public var workouts: [PastedWorkout]
    /// Lines with nothing of theirs in `workouts`, in the order they came.
    public var leftOut: [LeftOutLine]
    /// The unit taken for the weights that named none; nil if every weight did, or none came.
    public var assumedUnit: WeightUnit?

    /// How many rows want a look before they're kept.
    public var checkCount: Int {
        workouts.flatMap(\.rows).filter(\.needsCheck).count
    }
}

public struct PastedWorkout: Equatable, Sendable {
    /// As the plan named it, "Push" or "Monday"; empty when it didn't.
    public var name: String
    public var rows: [PastedRow]

    /// The workout these rows make. An exercise in `PastedRow.created` or changed by
    /// `PastedRow.customized` has to be saved before it.
    public var workout: Workout {
        Workout(name: name, exercises: rows.map(\.row))
    }
}

/// One exercise as it was read, and what to say about how.
public struct PastedRow: Equatable, Sendable {
    /// The line it came from, counted from 1, and its words.
    public let line: Int
    public let text: String
    public var row: WorkoutExercise
    /// The exercise to create for it, when no exercise has its name.
    public var created: CreatedExercise?
    /// The change its exercise needs before it can hold what was written: a run in minutes, when
    /// the app's is by distance. It would reach every workout, so it is a question to ask.
    public var customized: Customization?
    public var notices: [PasteNotice]

    /// Whether anything in it was a guess, or couldn't be kept.
    public var needsCheck: Bool {
        notices.contains(where: \.needsCheck)
    }
}

/// A line that gave no row.
public struct LeftOutLine: Equatable, Sendable {
    public enum Reason: Sendable {
        /// Words around the plan: a tip, a greeting, a rest day.
        case talk
        /// It had numbers, or sat among the exercises, and couldn't be read.
        case unread
        /// A way of training the app has no place for: every minute on the minute, as many
        /// rounds as possible.
        case unsupported
    }

    public let line: Int
    public let text: String
    public let reason: Reason
}

/// Something the reader decided, or had to drop, on one row. Nothing it guesses goes without one.
public enum PasteNotice: Equatable, Sendable {
    /// Taken as this exercise from a name that isn't quite its own.
    case likelyName(said: String)
    /// No exercise has the name, so one would be created.
    case newExercise
    /// No sets and reps were written, so it starts at the exercise's usual.
    case usualAmount
    /// Reps or a time, with no word on how many sets.
    case oneSet
    /// Written as a range; the plan holds the low end.
    case range(low: Int, high: Int, PlanPart)
    /// "12 x 3", read as 3 sets of 12.
    case turnedAround(sets: Int, reps: Int)
    /// Bare numbers on something held, read as seconds.
    case takenAsSeconds
    /// The number at the end, with nothing saying it is a weight.
    case takenAsWeight(Double)
    /// "20 walking lunges", halved for an exercise planned a side at a time.
    case halved(Int)
    /// A heavy weight, for an exercise that holds one in each hand.
    case eachHand(Double)
    /// Taken as another exercise because of the weight: lighter than an empty bar, or a pair.
    case fromWeight(said: String)
    /// The exercise holds no weight, so this one is left out.
    case weightLeftOut(String)
    /// How the exercise is measured has to change to keep what was written.
    case changesMeasure(Measure)
    /// An amount the exercise can't be planned at, so it starts at its usual.
    case amountLeftOut(String)
    /// "10 per side", for an exercise the app counts both sides of together.
    case bothSides
    /// "Curls / dips 3 x 12", read as both, one after the other: it could be a choice.
    case takenAsSuperset
    /// Its superset goes round together, so its own number of sets gave way.
    case sharedSets(said: Int)
    /// A number past what a plan can hold, brought to its limit.
    case heldToLimit
    /// Words with no place in a plan: effort, tempo, a cue, another exercise to choose.
    case words(String)
    /// No weight was written, so it starts at the exercise's lightest.
    case startingWeight

    /// Whether to look at it, rather than only being able to.
    public var needsCheck: Bool {
        switch self {
        case .startingWeight, .words, .range: false
        default: true
        }
    }
}
