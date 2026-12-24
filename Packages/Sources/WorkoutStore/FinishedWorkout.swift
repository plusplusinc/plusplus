import Foundation

/// A workout just finished, as the screen after it reads and changes it: what was done, beside
/// the workout as it stood at the finish, and which exercises' plans take what was done. Keeping
/// the plan is the default for each. What the plans become (`next`) is worked out from the
/// workout at the finish every time, so a choice taken back, or a set corrected after one, leaves
/// nothing behind.
public struct FinishedWorkout: Equatable, Sendable {
    public var workoutSession: WorkoutSession
    /// The workout as it stood at the finish.
    public let workout: Workout
    /// The rows whose plan takes what was done.
    public private(set) var adopted: Set<WorkoutExercise.ID> = []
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
        if takesDone {
            adopted.insert(row)
        } else {
            adopted.remove(row)
        }
    }

    /// Takes the Watch's readings, those from before the workout's time started or after its end
    /// left out.
    public mutating func take(_ readings: [HeartRate]) {
        guard let end = workoutSession.endedAt else { return }
        heartRates = readings
            .filter { $0.at >= workoutSession.startedAt && $0.at <= end }
            .sorted { $0.at < $1.at }
    }

    /// The workout as it will be next time: as at the finish, each row adopted at what was done.
    public var next: Workout {
        var next = workout
        for difference in differences() where adopted.contains(difference.id) {
            guard var row = next.exercises.first(where: { $0.id == difference.id }),
                  let before = workout.exercises.first(where: { $0.id == difference.id })
            else { continue }
            // Merged, as a superset's rounds, which its first row speaks for, may have changed.
            row.plan = row.plan.merging(difference.plan, since: before.plan)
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
