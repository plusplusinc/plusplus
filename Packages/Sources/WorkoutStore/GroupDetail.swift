import Foundation

/// What a muscle group's own screen shows: its sets, by week too, the saved workouts that train
/// it, and its exercises.
public struct GroupDetail: Equatable, Sendable {
    public let recency: GroupRecency
    /// The period's weeks, oldest first.
    public let weeks: [GroupWeek]
    /// In the order given.
    public let workouts: [GroupWorkout]
    /// Every exercise for it in the workouts or the log: most sets in the period first, then the
    /// latest done, then by name.
    public let exercises: [GroupExercise]
}

/// A muscle group's sets in one calendar week of the period.
public struct GroupWeek: Equatable, Sendable {
    public let firstDay: Date
    public let isThisWeek: Bool
    public internal(set) var sets = 0
}

/// A saved workout that trains a muscle group, and its exercises that do.
public struct GroupWorkout: Identifiable, Equatable, Sendable {
    public let workout: Workout
    /// In the workout's order, one in two rows once.
    public let exercises: [Exercise]

    public var id: Workout.ID {
        workout.id
    }
}

/// An exercise of a muscle group's, and what the log holds of it.
public struct GroupExercise: Identifiable, Equatable, Sendable {
    public let exercise: Exercise
    /// Its sets in the period, a round done one side at a time counted once.
    public internal(set) var sets = 0
    /// Its top set the last time it was done, before the period too, and when that workout
    /// started; nil for one never done.
    public internal(set) var last: Last?

    public struct Last: Equatable, Sendable {
        public let topSet: TopSet
        public let startedAt: Date
    }

    public var id: String {
        exercise.id
    }
}

extension [Workout] {
    /// The workouts with an exercise Balance counts toward `group` (`Exercise.muscleGroups`), in
    /// this list's order.
    public func training(_ group: MuscleGroup) -> [GroupWorkout] {
        compactMap { workout in
            var seen: Set<String> = []
            let exercises = workout.exercises.map(\.exercise).filter {
                $0.muscleGroups.contains(group) && seen.insert($0.id).inserted
            }
            return exercises.isEmpty ? nil : GroupWorkout(workout: workout, exercises: exercises)
        }
    }
}

extension WorkoutLog {
    /// `group` at `now`, with the saved `workouts`. Its sets are Balance's, so the weeks add up to
    /// the count on its row.
    public func detail(
        of group: MuscleGroup,
        workouts: [Workout],
        in list: ExerciseList,
        now: Date,
        calendar: Calendar,
    ) -> GroupDetail {
        let training = workouts.training(group)
        var byID: [String: GroupExercise] = [:]
        for exercise in training.flatMap(\.exercises) where byID[exercise.id] == nil {
            byID[exercise.id] = GroupExercise(exercise: exercise)
        }
        let period = period(now: now, calendar: calendar)
        var weeks = period.weeks.compactMap { days in
            days.first.map { first in
                GroupWeek(firstDay: first.date, isThisWeek: days.contains(where: \.isToday))
            }
        }
        // Newest first, so the first time an exercise is met is the last time it was done.
        for workoutSession in workoutSessions {
            let start = workoutSession.startedAt
            let week = start <= now ? weeks.lastIndex { $0.firstDay <= start } : nil
            for logged in workoutSession.loggedExercises(in: list) {
                guard let exercise = logged.exercise, exercise.muscleGroups.contains(group)
                else { continue }
                var entry = byID[exercise.id] ?? GroupExercise(exercise: exercise)
                if entry.last == nil {
                    entry.last = GroupExercise.Last(topSet: logged.topSet, startedAt: start)
                }
                if let week {
                    entry.sets += logged.rounds.count
                    weeks[week].sets += logged.rounds.count
                }
                byID[exercise.id] = entry
            }
        }
        return GroupDetail(
            recency: recency(
                of: group,
                sets: weeks.reduce(0) { $0 + $1.sets },
                in: list,
                now: now,
                calendar: calendar,
            ),
            weeks: weeks,
            workouts: training,
            exercises: byID.values.sorted(by: GroupExercise.isBefore),
        )
    }
}

extension GroupExercise {
    fileprivate static func isBefore(_ one: Self, _ other: Self) -> Bool {
        if one.sets != other.sets {
            return one.sets > other.sets
        }
        let (oneDone, otherDone) = (
            one.last?.startedAt ?? .distantPast,
            other.last?.startedAt ?? .distantPast,
        )
        if oneDone != otherDone {
            return oneDone > otherDone
        }
        return (one.exercise.name, one.id) < (other.exercise.name, other.id)
    }
}
