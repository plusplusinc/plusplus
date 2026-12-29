/// A workout's shape, as its row on the Workouts list shows it and the list's filters read it:
/// how long it takes, which groups it mainly works and in what share, the kind most of its
/// exercises are, and the equipment it uses.
public struct WorkoutSummary: Equatable, Sendable {
    /// The estimated length, in seconds (`Workout.estimatedSeconds`).
    public let seconds: Int
    /// Every group the workout mainly works with its share of the sets, most first, a tie in
    /// body order. The shares sum to 1.
    public let muscles: [Muscle]
    public let kind: ExerciseKind
    /// None for a workout of bodyweight exercises alone; `EquipmentList` orders and names them.
    public let equipment: Set<Equipment>

    public struct Muscle: Equatable, Sendable {
        public let group: MuscleGroup
        public let share: Double
    }

    /// The seconds a rep takes, with its share of settling in and re-gripping, so 10 reps is
    /// 50 s (the maintainer's figure, 2026-11-23).
    public static let secondsPerRep = 5
    /// The shortest workout that fills a row's bar, in shown minutes.
    public static let shortestFullBar = 30

    /// The length as the row reads it and the Length filter compares: the estimate to the
    /// nearest 5 minutes, never under 5.
    public var minutes: Int {
        Self.minutes(seconds)
    }

    /// `minutes` as a workout's row reads them, "35 min", as the top of its screen does
    /// (`Workout.length`).
    public var length: String {
        Self.length(seconds)
    }

    fileprivate static func minutes(_ seconds: Int) -> Int {
        let fives = (Double(seconds) / 300).rounded()
        return max(5, Int(fives) * 5)
    }

    fileprivate static func length(_ seconds: Int) -> String {
        "\(minutes(seconds)) min"
    }

    /// The first `limit` muscles, the ones a row names, and every muscle past them, each on its
    /// own and still most first, so a bar of them all runs longest to shortest (decided
    /// 2026-11-23); none past them when there are no more.
    public func segments(limit: Int) -> (named: [Muscle], rest: [Muscle]) {
        (Array(muscles.prefix(limit)), Array(muscles.dropFirst(limit)))
    }

    /// The minutes a full bar stands for among `summaries`, the workouts a list shows: the
    /// longest of them as their rows read (`minutes`), but never under `shortestFullBar`, so a
    /// list of short workouts draws no bar full, and an empty one never divides by zero. Shown
    /// minutes, so two rows that read the same length draw the same bar (decided 2026-11-22).
    public static func fullBarMinutes(among summaries: some Sequence<Self>) -> Int {
        max(shortestFullBar, summaries.map(\.minutes).max() ?? 0)
    }

    /// How much of a full bar of `fullBar` minutes this workout's bar fills.
    public func fill(of fullBar: Int) -> Double {
        min(1, Double(minutes) / Double(fullBar))
    }
}

extension Workout {
    /// How long the workout takes, in seconds, walked in the order its sets are done
    /// (`setOrder`): each set's work (`Exercise.estimatedSeconds(of:)`), and between each two the
    /// rest the live workout runs (`rest(after:before:)`), nothing after the last. Before each set,
    /// the "Start in" the live workout runs (`startIn(before:after:)`): as each exercise comes
    /// up, and before a set's other side.
    public var estimatedSeconds: Int {
        let order = setOrder
        let rows = Dictionary(exercises.map { ($0.id, $0) }) { first, _ in first }
        var total = 0
        for (index, set) in order.enumerated() {
            if let row = rows[set.row] {
                total += Self.startIn(before: set, after: index > 0 ? order[index - 1] : nil)
                total += row.exercise
                    .estimatedSeconds(of: row.plannedNumbers(round: set.round).target)
            }
            let next = order.indices.contains(index + 1) ? order[index + 1] : nil
            total += rest(after: set, before: next)
        }
        return total
    }

    /// The length its row reads, in minutes (`WorkoutSummary.minutes`), without the rest of its
    /// shape.
    public var minutes: Int {
        WorkoutSummary.minutes(estimatedSeconds)
    }

    /// The length its row reads (`WorkoutSummary.length`), without the rest of its shape; nil
    /// with no exercises.
    public var length: String? {
        exercises.isEmpty ? nil : WorkoutSummary.length(estimatedSeconds)
    }

    /// `length` as a duration.
    public var estimate: Duration? {
        exercises.isEmpty ? nil : .seconds(minutes * 60)
    }

    /// The workout's shape, nil with no exercises. A group's share counts each exercise's sets
    /// in full toward every group it mainly works (`Exercise.mainGroups`). The kind is the one
    /// most rows' exercises are (`[Exercise].kind`).
    public var summary: WorkoutSummary? {
        guard !exercises.isEmpty else { return nil }
        var sets: [MuscleGroup: Int] = [:]
        for row in exercises {
            for group in row.exercise.mainGroups {
                sets[group, default: 0] += row.rounds.count
            }
        }
        let total = Double(sets.values.reduce(0, +))
        let muscles = MuscleGroup.allCases
            .filter { sets[$0] != nil }
            .enumerated()
            .sorted { (sets[$0.element] ?? 0, -$0.offset) > (sets[$1.element] ?? 0, -$1.offset) }
            .map { WorkoutSummary.Muscle(
                group: $0.element,
                share: Double(sets[$0.element] ?? 0) / total,
            ) }
        let rowExercises = exercises.map(\.exercise)
        return WorkoutSummary(
            seconds: estimatedSeconds,
            muscles: muscles,
            kind: rowExercises.kind,
            equipment: rowExercises.equipment,
        )
    }
}
