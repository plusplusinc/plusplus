import Foundation

/// A workout the week plan has coming, at its day's time
/// (`WeekPlan.upcoming(finishes:now:calendar:days:minutes:name:)`).
public struct UpcomingWorkout: Equatable, Sendable {
    /// When it starts: the day's time, on that day.
    public let startsAt: Date
    public let workoutID: Workout.ID
    /// Whether it is the workout next. Those after it are as if each before them were done on its
    /// day, so a miss moves them.
    public let isNext: Bool
    /// The name the workout shows in a list.
    public let name: String
    /// How long it takes, as its row reads (`Workout.minutes`).
    public let minutes: Int

    public init(startsAt: Date, workoutID: Workout.ID, isNext: Bool, name: String, minutes: Int) {
        self.startsAt = startsAt
        self.workoutID = workoutID
        self.isNext = isNext
        self.name = name
        self.minutes = minutes
    }

    /// Its start's time, "6:00 PM", or "18:00" where the clock is set so.
    public func timeText(locale: Locale, calendar: Calendar) -> String {
        startsAt.formatted(dateStyle(locale: locale, calendar: calendar).hour().minute())
    }
}
