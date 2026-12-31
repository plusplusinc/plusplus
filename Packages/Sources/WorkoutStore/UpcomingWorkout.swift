import Foundation

/// A workout the routine has coming, at its day's time
/// (`Subroutine.upcoming(finishes:now:calendar:days:called:minutes:name:)`).
public struct UpcomingWorkout: Equatable, Sendable {
    /// When it starts: the day's time, on that day.
    public let startsAt: Date
    /// Whose it is. With its day, what tells it from every other, as a subroutine has at most one
    /// a day and two may start at the same time.
    public let subroutineID: Subroutine.ID
    /// The name on its subroutine's card (`Routine.name(of:)`); nil in a routine of one, where
    /// there is no other to tell it from.
    public let subroutineName: String?
    public let workoutID: Workout.ID
    /// Whether it is its subroutine's next. Those after it are as if each before them were done on
    /// its day, so a miss moves them.
    public let isNext: Bool
    /// The name the workout shows in a list.
    public let name: String
    /// How long it takes, as its row reads (`Workout.minutes`).
    public let minutes: Int

    public init(
        startsAt: Date,
        subroutineID: Subroutine.ID,
        subroutineName: String? = nil,
        workoutID: Workout.ID,
        isNext: Bool,
        name: String,
        minutes: Int,
    ) {
        self.startsAt = startsAt
        self.subroutineID = subroutineID
        self.subroutineName = subroutineName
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
