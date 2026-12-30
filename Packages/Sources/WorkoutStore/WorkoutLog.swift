import Foundation

/// The record of finished workout sessions, newest first, and the calendar's weeks of them
/// (`LogWeeks`).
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

    /// The calendar's weeks up to `now`, with the days a workout session started on.
    public func weeks(now: Date, calendar: Calendar) -> LogWeeks {
        LogWeeks(workoutSessions: workoutSessions, calendar: calendar, now: now)
    }
}
