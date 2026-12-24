import Foundation

/// What a muscle group's own screen shows: its sets, by week too, and the saved workouts that
/// train it.
public struct GroupDetail: Equatable, Sendable {
    public let recency: GroupRecency
    /// The period's weeks, oldest first.
    public let weeks: [GroupWeek]
    /// In the order given.
    public let workouts: [GroupWorkout]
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
        let period = period(now: now, calendar: calendar)
        var weeks = period.weeks.compactMap { days in
            days.first.map { first in
                GroupWeek(firstDay: first.date, isThisWeek: days.contains(where: \.isToday))
            }
        }
        for workoutSession in inPeriod(now: now, calendar: calendar) {
            guard let week = weeks.lastIndex(where: {
                $0.firstDay <= workoutSession.startedAt
            }) else { continue }
            weeks[week].sets += workoutSession.loggedExercises(in: list)
                .filter { $0.exercise?.muscleGroups.contains(group) ?? false }
                .reduce(0) { $0 + $1.rounds.count }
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
            workouts: workouts.training(group),
        )
    }
}
