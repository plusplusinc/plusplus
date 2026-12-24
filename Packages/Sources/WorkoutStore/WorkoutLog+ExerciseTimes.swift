import Foundation

/// One time an exercise was done: the finished workout session it was in, and the exercise as
/// that workout session did it, its rounds and sides.
public struct ExerciseTime: Identifiable, Equatable, Sendable {
    public let workoutSessionID: WorkoutSession.ID
    /// The workout's name as it was.
    public let workoutName: String
    /// When the workout session started; its day is this one's, as its row in Log reads.
    public let startedAt: Date
    public let endedAt: Date
    public let exercise: LoggedExercise

    /// An exercise appears once in a workout session (`loggedExercises(in:)`), so the workout
    /// session names the time.
    public var id: WorkoutSession.ID {
        workoutSessionID
    }

    init(_ workoutSession: WorkoutSession, _ exercise: LoggedExercise) {
        workoutSessionID = workoutSession.id
        workoutName = workoutSession.workoutName
        startedAt = workoutSession.startedAt
        endedAt = workoutSession.endedAt ?? .distantPast
        self.exercise = exercise
    }
}

extension WorkoutLog {
    /// Where each exercise was done: its id to the positions in `workoutSessions` of those with a
    /// set of it, newest first. Built once with the log, so a lookup regroups only the workout
    /// sessions that hold the exercise.
    static func positions(in workoutSessions: [WorkoutSession]) -> [String: [Int]] {
        var positions: [String: [Int]] = [:]
        for (position, workoutSession) in workoutSessions.enumerated() {
            for set in workoutSession.sets where positions[set.exerciseID]?.last != position {
                positions[set.exerciseID, default: []].append(position)
            }
        }
        return positions
    }

    /// Every time the exercise was done, newest first.
    public func times(of exerciseID: String, in list: ExerciseList) -> [ExerciseTime] {
        holding(exerciseID).compactMap { time(of: exerciseID, in: $0, list: list) }
    }

    /// The newest time the exercise was done in a workout session that finished before `date`,
    /// in any workout; nil for none.
    public func lastTime(
        of exerciseID: String,
        before date: Date,
        in list: ExerciseList,
    ) -> ExerciseTime? {
        holding(exerciseID)
            .first { ($0.endedAt ?? .distantFuture) < date }
            .flatMap { time(of: exerciseID, in: $0, list: list) }
    }

    /// The workout sessions with a set of the exercise, newest first, read as they are reached.
    func holding(_ exerciseID: String) -> some Collection<WorkoutSession> {
        (positions[exerciseID] ?? []).lazy.map { workoutSessions[$0] }
    }

    private func time(
        of exerciseID: String,
        in workoutSession: WorkoutSession,
        list: ExerciseList,
    ) -> ExerciseTime? {
        // Its sets alone, so a lookup per exercise never regroups the rest of the workout.
        var only = workoutSession
        only.sets = workoutSession.sets.filter { $0.exerciseID == exerciseID }
        return only.loggedExercises(in: list).first.map { ExerciseTime(workoutSession, $0) }
    }
}
