import Foundation

/// The record of finished workout sessions, newest first, and its readings: the calendar's
/// weeks (`LogWeeks`), and an opened workout session's exercises against the time before.
public struct WorkoutLog: Equatable, Sendable {
    /// Finished workout sessions, the latest finish first.
    public let workoutSessions: [WorkoutSession]

    public init(workoutSessions: [WorkoutSession]) {
        self.workoutSessions = workoutSessions
            .filter { !$0.isInProgress }
            .sorted { one, other in
                let (oneEnd, otherEnd) = (
                    one.endedAt ?? .distantPast,
                    other.endedAt ?? .distantPast,
                )
                return oneEnd != otherEnd ? oneEnd > otherEnd : one.id.uuidString < other.id
                    .uuidString
            }
    }

    /// The log without `id`'s workout session, as Log shows it until a workout just finished
    /// comes in; the whole log with none.
    public func leavingOut(_ id: WorkoutSession.ID?) -> Self {
        guard let id else { return self }
        return Self(workoutSessions: workoutSessions.filter { $0.id != id })
    }

    public func workoutSession(id: WorkoutSession.ID) -> WorkoutSession? {
        workoutSessions.first { $0.id == id }
    }

    /// The workout session's exercises in the order done, each with the change from the newest
    /// workout session that finished before this one started and has a set of the same exercise.
    public func exercises(
        of workoutSession: WorkoutSession,
        in list: ExerciseList,
    ) -> [(exercise: LoggedExercise, change: Change)] {
        let exercises = workoutSession.loggedExercises(in: list)
        var earlier: [String: TopSet] = [:]
        // Newest first, only until each is found: this runs as an opened workout is drawn.
        var missing = Set(exercises.map(\.id))
        for previous in workoutSessions where !missing.isEmpty {
            guard (previous.endedAt ?? .distantFuture) < workoutSession.startedAt,
                  previous.sets.contains(where: { missing.contains($0.exerciseID) })
            else { continue }
            for exercise in previous.loggedExercises(in: list)
                where missing.remove(exercise.id) != nil
            {
                earlier[exercise.id] = exercise.topSet
            }
        }
        return exercises.map { exercise in
            (exercise, exercise.topSet.change(from: earlier[exercise.id]))
        }
    }

    /// The calendar's weeks up to `now`, with the days a workout session started on.
    public func weeks(now: Date, calendar: Calendar) -> LogWeeks {
        LogWeeks(workoutSessions: workoutSessions, calendar: calendar, now: now)
    }
}
