import Foundation

/// What was done for a muscle group in the period, as its own screen shows: its sets, when it was
/// last trained, and the workouts that worked it.
public struct GroupDetail: Equatable, Sendable {
    public let recency: GroupRecency
    /// The period's workout sessions with a set for the group, newest first.
    public let workouts: [GroupWorkout]
}

/// A finished workout session, with only its exercises that work a muscle group, in the order done.
public struct GroupWorkout: Identifiable, Equatable, Sendable {
    public let workoutSession: WorkoutSession
    public let exercises: [LoggedExercise]

    public var id: WorkoutSession.ID {
        workoutSession.id
    }
}

extension WorkoutLog {
    /// `group` at `now`. Its sets are Balance's, so its exercises' add up to the count on its row.
    public func detail(
        of group: MuscleGroup,
        in list: ExerciseList,
        now: Date,
        calendar: Calendar,
    ) -> GroupDetail {
        let recent = inPeriod(now: now, calendar: calendar)
        let workouts = recent.compactMap { workoutSession -> GroupWorkout? in
            let exercises = workoutSession.loggedExercises(in: list).working(group)
            return exercises.isEmpty
                ? nil
                : GroupWorkout(workoutSession: workoutSession, exercises: exercises)
        }
        return GroupDetail(
            recency: recency(
                of: group,
                sets: workouts.flatMap(\.exercises).sets(for: group),
                in: list,
                now: now,
                calendar: calendar,
            ),
            workouts: workouts,
        )
    }
}
