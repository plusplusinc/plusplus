import Foundation

/// A workout just finished, for what still comes for it: what was done, and the workout as it stood
/// at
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
}
