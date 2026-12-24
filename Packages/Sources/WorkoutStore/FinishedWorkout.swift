import Foundation

/// What an exercise's plan becomes after a workout, where it doesn't stay.
public enum NextPlan: Equatable, Sendable {
    /// What was done.
    case done
    /// Numbers set by hand.
    case own(ExercisePlan)
}

/// What fills in an exercise's numbers for next time in one tap.
public enum NextPreset: Equatable, Sendable {
    case planned
    case done
}

/// A workout just finished, as the screen after it reads and changes it: what was done, beside
/// the workout as it stood at the finish, and which exercises' plans take what was done, or
/// numbers of their own (`NextPlan`). Keeping the plan is the default for each. What the plans
/// become (`next`) is worked out from the workout at the finish every time, so a choice taken
/// back, or a set corrected after one, leaves nothing behind.
public struct FinishedWorkout: Equatable, Sendable {
    public var workoutSession: WorkoutSession
    /// The workout as it stood at the finish.
    public let workout: Workout
    /// What each row's plan becomes; a row not in it keeps its own.
    public private(set) var choices: [WorkoutExercise.ID: NextPlan] = [:]
    /// The Watch's heart rate through it, once it has come over; empty until then, and with none.
    public private(set) var heartRates: [HeartRate] = []

    public init(workoutSession: WorkoutSession, workout: Workout) {
        self.workoutSession = workoutSession
        self.workout = workout
    }

    /// The exercises done at other numbers than planned, in the workout's order.
    public func differences(locale: Locale = .current) -> [PlanDifference] {
        workoutSession.differences(in: workout, locale: locale)
    }

    /// The names of the exercises with no set done.
    public var notDone: [String] {
        workoutSession.notDone(in: workout)
    }

    /// Has `row`'s plan take what was done, or keep what it was.
    public mutating func adopt(_ row: WorkoutExercise.ID, _ takesDone: Bool) {
        choices[row] = takesDone ? .done : nil
    }

    /// Has `row`'s plan take the numbers of `plan`, set by hand. The rounds of a superset are the
    /// same for all its rows, so only the one that speaks for them changes them.
    public mutating func setNext(_ row: WorkoutExercise.ID, _ plan: ExercisePlan) {
        guard let before = workout.exercises.first(where: { $0.id == row }) else { return }
        var plan = plan
        if !speaksForRounds(before) {
            plan.sets = before.plan.sets
        }
        choices[row] = .own(plan)
    }

    /// The preset that `row`'s numbers for next time match, however they were set; nil where they
    /// match neither. A superset's rounds count only for the row that speaks for them.
    public func preset(of row: WorkoutExercise.ID) -> NextPreset? {
        guard let before = workout.exercises.first(where: { $0.id == row }),
              let next = next.exercises.first(where: { $0.id == row })
        else { return nil }
        func matches(_ plan: ExercisePlan) -> Bool {
            var other = before
            other.plan = plan
            if !speaksForRounds(before) {
                other.plan.sets = next.plan.sets
            }
            return other.plan.sets == next.plan.sets && next.rounds.allSatisfy { round in
                let (one, another) = (
                    next.plannedNumbers(round: round),
                    other.plannedNumbers(round: round),
                )
                return one.target.isSame(as: another.target) && one.hasSameWeight(as: another)
            }
        }
        if matches(before.plan) { return .planned }
        let done = differences().first { $0.id == row }
        return done.map { matches($0.plan) } == true ? .done : nil
    }

    /// The numbers of `row` to set for next time, in order: its reps or time, its weight, and
    /// first its sets where fewer were done than planned.
    public func partsToSet(of row: WorkoutExercise.ID) -> [PlanPart] {
        guard let before = workout.exercises.first(where: { $0.id == row }),
              let difference = differences().first(where: { $0.id == row })
        else { return [] }
        let setsDiffer = difference.plan.sets != before.plan.sets
        return before.exercise.planParts.filter { $0 != .sets || setsDiffer }
    }

    /// Whether `row`'s difference holds its superset's rounds, as the first of its rows does; true
    /// for a plain row.
    private func speaksForRounds(_ row: WorkoutExercise) -> Bool {
        guard let superset = row.supersetID else { return true }
        return workout.exercises.first { $0.supersetID == superset }?.id == row.id
    }

    /// Takes the Watch's readings, those from before the workout's time started or after its end
    /// left out.
    public mutating func take(_ readings: [HeartRate]) {
        guard let end = workoutSession.endedAt else { return }
        heartRates = readings
            .filter { $0.at >= workoutSession.startedAt && $0.at <= end }
            .sorted { $0.at < $1.at }
    }

    /// The workout as it will be next time: as at the finish, each row chosen for at what was done
    /// or at the numbers set. Only a row done at other numbers than its plan's: one put right to
    /// match it, which the screen no longer asks about, keeps its plan.
    public var next: Workout {
        var next = workout
        for difference in differences() {
            guard let choice = choices[difference.id],
                  var row = next.exercises.first(where: { $0.id == difference.id }),
                  let before = workout.exercises.first(where: { $0.id == difference.id })
            else { continue }
            // Merged, as a superset's rounds, which its first row speaks for, may have changed.
            let plan = switch choice {
            case .done: difference.plan
            case let .own(plan): plan
            }
            row.plan = row.plan.merging(plan, since: before.plan)
            next.update(row)
        }
        return next
    }
}

// MARK: Its shape over time

/// A set done, on a line from the workout's start, 0, to its end, 1.
public struct DoneSet: Equatable, Sendable {
    public let at: Double
    /// Whether any of its numbers went over its plan's, and whether any fell short.
    public let isMore: Bool
    public let isLess: Bool
}

/// A workout's heart rate over it, on the same line.
public struct HeartRateLine: Equatable, Sendable {
    public struct Point: Equatable, Sendable {
        public let at: Double
        /// From the lowest drawn, 0, to the highest, 1.
        public let level: Double
    }

    /// Beats a minute, whole.
    public let average: Int
    public let highest: Int
    /// The line, broken where the Watch stopped reading for a while.
    public let runs: [[Point]]
}

extension FinishedWorkout {
    /// The seconds it lasted, pauses left out; never zero, to divide by.
    private var length: Double {
        max(workoutSession.clock(at: workoutSession.endedAt ?? workoutSession.startedAt), 1)
    }

    private func place(of date: Date) -> Double {
        (workoutSession.clock(at: date) / length).clamped(to: 0 ... 1)
    }

    /// Every set done, a set done a side at a time once, in the order done.
    public var doneSets: [DoneSet] {
        var order: [PlannedSet] = []
        var sides: [PlannedSet: [LoggedSet]] = [:]
        for set in workoutSession.sets {
            if sides[set.planned.wholeSet] == nil {
                order.append(set.planned.wholeSet)
            }
            sides[set.planned.wholeSet, default: []].append(set)
        }
        return order.compactMap { key in
            guard let sides = sides[key], let last = sides.last else { return nil }
            let ways = sides.flatMap(\.againstPlan)
            return DoneSet(
                at: place(of: last.loggedAt),
                isMore: ways.contains(.more),
                isLess: ways.contains(.less),
            )
        }
    }

    /// How many points the line is drawn from, at most: finer than that, it reads as noise.
    private static let linePoints = 120
    /// The Watch reads about every five seconds; a gap longer than this breaks the line.
    private static let longestGap: TimeInterval = 60
    /// Fewer readings than this are no line, as from a Watch put on at the end.
    private static let fewestReadings = 6

    /// Its heart rate, or nil with too little of it to draw.
    public var heartRateLine: HeartRateLine? {
        guard heartRates.count >= Self.fewestReadings else { return nil }
        let beats = heartRates.map(\.beatsPerMinute)
        let size = max(1, (heartRates.count + Self.linePoints - 1) / Self.linePoints)
        // Runs apart by a gap, each thinned to the mean of `size` readings at a time.
        let runs = heartRates.reduce(into: [[HeartRate]]()) { runs, reading in
            if let last = runs.last?.last,
               reading.at.timeIntervalSince(last.at) <= Self.longestGap
            {
                runs[runs.count - 1].append(reading)
            } else {
                runs.append([reading])
            }
        }
        .map { run in
            stride(from: 0, to: run.count, by: size).map { start in
                let part = run[start ..< min(start + size, run.count)]
                let mean = part.map(\.beatsPerMinute).reduce(0, +) / Double(part.count)
                return (at: place(of: part[part.startIndex + part.count / 2].at), beats: mean)
            }
        }
        let drawn = runs.joined().map(\.beats)
        guard let low = drawn.min(), let high = drawn.max(), let highest = beats.max() else {
            return nil
        }
        // A heart rate that hardly moved draws nearly flat, not stretched to the full height.
        let range = max(high - low, 20)
        return HeartRateLine(
            average: Int((beats.reduce(0, +) / Double(beats.count)).rounded()),
            highest: Int(highest.rounded()),
            runs: runs.map { run in
                run.map { HeartRateLine.Point(at: $0.at, level: ($0.beats - low) / range) }
            },
        )
    }
}

extension LoggedSet {
    /// How its reps, time, or distance, and its weight, each stand against the plan's.
    var againstPlan: [AgainstPlan] {
        [
            AgainstPlan(
                Double(numbers.target.amount),
                planned: Double(plannedNumbers.target.amount),
            ),
            AgainstPlan(
                numbers.weight?.kilograms ?? 0,
                planned: plannedNumbers.weight?.kilograms ?? 0,
                within: Weight.sameMass,
            ),
        ]
    }
}
