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
    /// The heart rate through it, from the Watch once it has come over, or from Apple Health;
    /// empty until then, and with none.
    public private(set) var heartRates: [HeartRate] = []

    public init(workoutSession: WorkoutSession, workout: Workout) {
        self.workoutSession = workoutSession
        self.workout = workout
    }

    /// The exercises done at other numbers than planned, in the workout's order.
    public func differences(locale: Locale = .current) -> [PlanDifference] {
        workoutSession.differences(in: workout, locale: locale)
    }

    /// The rows of the exercise `id` done at other numbers than planned, each with its own choice.
    public func differences(
        of id: Exercise.ID,
        locale: Locale = .current,
    ) -> [PlanDifference] {
        differences(locale: locale).filter { difference in
            workout.exercises.contains { $0.id == difference.id && $0.exercise.id == id }
        }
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
        if !workout.speaksForRounds(before) {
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
            if !workout.speaksForRounds(before) {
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

    /// Takes its readings, those from before the workout's time started, after its end, or in a
    /// pause left out: a pause has no length to draw them along.
    public mutating func take(_ readings: [HeartRate]) {
        guard let end = workoutSession.endedAt else { return }
        let isPaused = { [pauses = workoutSession.pauses] (date: Date) in
            pauses.contains { $0.start < date && date < $0.end }
        }
        heartRates = readings
            .filter { $0.at >= workoutSession.startedAt && $0.at <= end && !isPaused($0.at) }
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

extension LoggedSet {
    /// How its reps, time, or distance, and its weight, each stand against the plan's.
    var againstPlan: [AgainstPlan] {
        let standing = numbers.against(plannedNumbers)
        return [standing.target, standing.weight]
    }
}
