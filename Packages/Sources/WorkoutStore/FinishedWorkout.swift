import Foundation

/// A workout just finished, for the screen after it: what was done, and the workout as it stood at
/// the finish.
public struct FinishedWorkout: Equatable, Sendable {
    public var workoutSession: WorkoutSession
    /// The workout as it stood at the finish.
    public let workout: Workout
    /// The Watch's heart rate through it, once it has come over; empty until then, and with none.
    /// That it came is all it is for (`AppSession.showsFinishWithWatch`).
    public private(set) var heartRates: [HeartRate] = []

    public init(
        workoutSession: WorkoutSession,
        workout: Workout,
    ) {
        self.workoutSession = workoutSession
        self.workout = workout
    }

    /// Takes those of `readings` that are the workout's (`HeartRateReadings`).
    public mutating func take(_ readings: [HeartRate]) {
        heartRates = HeartRateReadings(readings, of: workoutSession).readings
    }

    /// Whether what was done lists the workout's own rows, in its order, so each can turn into
    /// what was done of it where it is. Not with an exercise left out, which the list doesn't
    /// have, nor with them done in another order.
    public func keepsRows(in list: ExerciseList) -> Bool {
        workoutSession.items(in: list, of: workout).map(\.id)
            == workout.exercises.map { .init(row: $0.id, exercise: $0.exercise.id) }
    }
}
