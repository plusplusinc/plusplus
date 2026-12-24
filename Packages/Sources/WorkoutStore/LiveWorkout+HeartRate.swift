import Foundation

// A workout's heart rate while it runs: its readings, and the line they draw so far.

extension [HeartRate] {
    /// Keeps `reading` in its place by when it was read; one already kept is dropped.
    public mutating func keep(_ reading: HeartRate) {
        let place = lastIndex { $0.at <= reading.at }.map { $0 + 1 } ?? 0
        guard place == 0 || self[place - 1].at != reading.at else { return }
        insert(reading, at: place)
    }

    /// Keeps those of `others`, read somewhere else, that fall where this has none near
    /// (`HeartRate.gapFilled`): what it missed, and never a second source between its own.
    public mutating func fillGaps(from others: [HeartRate]) {
        let own = self
        for reading in others {
            let next = own.firstIndex { $0.at > reading.at } ?? own.endIndex
            let near = own[Swift.max(next - 1, 0) ..< Swift.min(next + 1, own.endIndex)]
            if near.allSatisfy({
                abs($0.at.timeIntervalSince(reading.at)) > HeartRate.gapFilled
            }) {
                keep(reading)
            }
        }
    }
}

extension LiveWorkout {
    /// The workout as if it had finished at its newest reading or log, with its heart rate of
    /// `readings`, for the after-workout chart to draw over the workout so far. Readings taken
    /// in the pause it is in are left out, as a finished workout's are: a pause has no length.
    public func soFar(with readings: [HeartRate]) -> FinishedWorkout {
        let pausedAt = workoutSession.pausedAt ?? .distantFuture
        let readings = readings.filter { $0.at <= pausedAt }
        var ended = workoutSession
        ended.endedAt = ([workoutSession.startedAt] + workoutSession.sets.map(\.loggedAt)
            + readings.map(\.at)).max()
        var soFar = FinishedWorkout(workoutSession: ended, workout: workout)
        soFar.take(readings)
        return soFar
    }

    /// How many sets of each exercise the workout plans, over all its rows.
    public var plannedSets: [Exercise.ID: Int] {
        workout.exercises.reduce(into: [:]) { $0[$1.exercise.id, default: 0] += $1.plan.sets }
    }
}
