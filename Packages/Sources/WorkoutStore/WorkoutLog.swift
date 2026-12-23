import Foundation

/// The record of finished workout sessions, newest first, and its readings: an opened workout
/// session's exercises against the time before, the diff over the period (`LogPeriod`), and what
/// has been left alone. Days are calendar days, and a workout session's day is the one it started
/// on, as its row reads: it is `n` days ago when `n` days lie between the start of that day and
/// the start of today.
public struct WorkoutLog: Equatable, Sendable {
    /// Finished workout sessions, the latest finish first.
    public let workoutSessions: [WorkoutSession]
    /// Each exercise's workout sessions (`positions(in:)`).
    let positions: [String: [Int]]

    public init(workoutSessions: [WorkoutSession]) {
        let finished = workoutSessions
            .filter { !$0.isInProgress }
            .sorted { one, other in
                let (oneEnd, otherEnd) = (
                    one.endedAt ?? .distantPast,
                    other.endedAt ?? .distantPast,
                )
                return oneEnd != otherEnd ? oneEnd > otherEnd : one.id.uuidString < other.id
                    .uuidString
            }
        self.workoutSessions = finished
        positions = Self.positions(in: finished)
    }

    /// The index follows from the workout sessions, so it takes no part.
    public static func == (one: Self, other: Self) -> Bool {
        one.workoutSessions == other.workoutSessions
    }

    /// The log without `id`'s workout session, as History shows it until a workout just finished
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
        workoutSession.loggedExercises(in: list).map { exercise in
            let earlier = lastTime(of: exercise.id, before: workoutSession.startedAt, in: list)
            return (exercise, exercise.topSet.change(from: earlier?.exercise.topSet))
        }
    }

    /// How many days before `now` the workout session started, in `calendar`'s days.
    static func daysAgo(_ workoutSession: WorkoutSession, now: Date, calendar: Calendar) -> Int {
        let start = calendar.startOfDay(for: workoutSession.startedAt)
        let today = calendar.startOfDay(for: now)
        return calendar.dateComponents([.day], from: start, to: today).day ?? 0
    }

    /// The workout sessions started in the period around `now`, newest first.
    func inPeriod(now: Date, calendar: Calendar) -> [WorkoutSession] {
        let firstDay = LogPeriod.firstDay(calendar: calendar, now: now)
        // Bounded by `now` as History's count and calendar are (`LogPeriod`).
        return workoutSessions.filter { $0.startedAt >= firstDay && $0.startedAt <= now }
    }

    /// The period around `now`, with the days a workout session started on.
    public func period(now: Date, calendar: Calendar) -> LogPeriod {
        LogPeriod(workoutSessions: workoutSessions, calendar: calendar, now: now)
    }

    /// Every exercise in the workout sessions, each its times in them, newest first; the
    /// exercises in the order the oldest workout session first did them.
    func history(of workoutSessions: [WorkoutSession], in list: ExerciseList) -> [[ExerciseTime]] {
        var order: [String] = []
        var times: [String: [ExerciseTime]] = [:]
        for workoutSession in workoutSessions.reversed() {
            for exercise in workoutSession.loggedExercises(in: list) {
                if times[exercise.id] == nil {
                    order.append(exercise.id)
                }
                times[exercise.id, default: []].append(ExerciseTime(workoutSession, exercise))
            }
        }
        return order.compactMap { times[$0]?.reversed() }
    }
}
