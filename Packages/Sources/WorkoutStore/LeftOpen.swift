import Foundation

/// A workout left open: two hours with nothing logged (decided 2026-12-23). The phone then asks
/// whether it is done, and a Finish on either device ends it at its last logged set
/// (`LiveWorkout.finishing(at:)`), so the hours after it are never the workout's, in Log or in
/// Apple Health, unless the person chose to keep going (`WorkoutSession.keptGoingAt`): in the
/// question, or with Continue from a pause, on either device.
///
/// The two hours are the time of day's, not the workout's clock's: a pause does not stop them,
/// as a workout paused and forgotten is as forgotten as one left running. They run from the last
/// set logged, from Start with none logged, or from when the person kept going.
public struct LeftOpen: Equatable, Sendable {
    /// How long with nothing logged, in seconds.
    public static let limit = 7200.0

    /// When a set was last logged, or the workout started with none, whether or not the person
    /// kept going since.
    public let since: Date

    /// `since` as read at `now`: its time, "3:42 PM", with its day where that isn't today,
    /// "Dec 22 at 3:42 PM". A time, not how long ago, stays true for as long as it shows.
    public func sinceText(at now: Date, locale: Locale, calendar: Calendar = .current) -> String {
        let style = dateStyle(locale: locale, calendar: calendar).hour().minute()
        let isToday = calendar.isDate(since, inSameDayAs: now)
        return since.formatted(isToday ? style : style.month(.abbreviated).day())
    }
}

/// A Finish of a workout left open: when it came, and the pauses the workout had then, which
/// ending it at its last set dropped. Kept, so what the other device did before it, heard after,
/// joins the workout as it stood (`LiveWorkout.joining(_:leftOpen:)`).
public struct LeftOpenFinish: Codable, Equatable, Sendable {
    let at: Date
    let pauses: [DateInterval]
    let pausedAt: Date?

    /// The Finish at `date` of `workoutSession`, as it stood just before.
    public init(of workoutSession: WorkoutSession, at date: Date) {
        at = date
        pauses = workoutSession.pauses
        pausedAt = workoutSession.pausedAt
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
    /// (`loggingCount(at:)`). Kept going with only after `now`, as when the other device's
    /// earlier Finish is heard late, it wasn't yet.
    public func leftOpenDate(at now: Date) -> Date {
        let last = loggingCount(at: now).lastLogged
        let kept = workoutSession.keptGoingAt.flatMap { $0 <= now ? $0 : nil }
        return max(last, kept ?? last).addingTimeInterval(LeftOpen.limit)
    }

    /// The person keeps going at `date`, `changed` what else that made of the workout session:
    /// left open, it isn't again until another two hours with nothing logged.
    public func keepingGoing(_ changed: WorkoutSession, at date: Date) -> WorkoutSession {
        guard leftOpen(at: date) != nil else { return changed }
        var kept = changed
        kept.keptGoingAt = date
        return kept
    }
}

extension WorkoutSession {
    /// When the last set was logged; the start with none.
    var lastLogged: Date {
        sets.map(\.loggedAt).max() ?? startedAt
    }

    /// Finished at its last logged set, whatever came after.
    func finishingAtLastLogged() -> Self {
        droppingPauses(after: lastLogged).finishing(at: lastLogged)
    }
}
