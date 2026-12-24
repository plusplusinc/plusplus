import Foundation

/// A workout left open: two hours with nothing logged (decided 2026-12-23). The phone then asks
/// whether it is done, and a Finish on either device ends it at its last logged set
/// (`LiveWorkout.finishing(at:)`), so the hours after it are never the workout's, in Log or in
/// Apple Health, unless the person chose to keep going (`WorkoutSession.keptGoingAt`).
///
/// The two hours are the time of day's, not the workout's clock's: a pause does not stop them,
/// as a workout paused and forgotten is as forgotten as one left running. They run from the last
/// set logged, from Start with none logged, or from Keep going.
public struct LeftOpen: Equatable, Sendable {
    /// How long with nothing logged, in seconds.
    public static let limit = 7200.0

    /// When a set was last logged, or the workout started with none, whether or not the person
    /// kept going since.
    public let since: Date

    /// `since` as read at `now`: its time, "3:42 PM", with its day where that isn't today,
    /// "Dec 22 at 3:42 PM". A time, not how long ago, stays true for as long as it shows.
    public func sinceText(at now: Date, locale: Locale, calendar: Calendar = .current) -> String {
        let isToday = calendar.isDate(since, inSameDayAs: now)
        let style = Date.FormatStyle(
            locale: locale,
            calendar: calendar,
            timeZone: calendar.timeZone,
        ).hour().minute()
        return since.formatted(isToday ? style : style.month(.abbreviated).day())
    }
}

extension LiveWorkout {
    /// The workout as left open at `now`; nil where it isn't.
    public func leftOpen(at now: Date) -> LeftOpen? {
        guard workoutSession.isInProgress, leftOpenDate(at: now) <= now else { return nil }
        return LeftOpen(since: loggingCount(at: now).lastLogged)
    }

    /// When the workout is left open, as it stands at `now`. A timed set counting is one being
    /// done, so it reads as logged now, and one that ran out as logged at its end, noticed or not
    /// (`loggingCount(at:)`).
    public func leftOpenDate(at now: Date) -> Date {
        let last = loggingCount(at: now).lastLogged
        return max(last, workoutSession.keptGoingAt ?? last).addingTimeInterval(LeftOpen.limit)
    }
}

extension WorkoutSession {
    /// When the last set was logged; the start with none.
    var lastLogged: Date {
        sets.map(\.loggedAt).max() ?? startedAt
    }

    /// Finished at its last logged set, whatever came after: a pause since, in progress or over,
    /// goes, and one the set was logged in ends there.
    func finishingAtLastLogged() -> Self {
        guard isInProgress else { return self }
        let end = lastLogged
        var ending = self
        if let pausedAt, pausedAt >= end {
            ending.pausedAt = nil
        }
        return ending.droppingPauses(after: end).finishing(at: end)
    }
}
