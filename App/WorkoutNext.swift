import DesignSystem
import Foundation
import Session
import WorkoutStore

/// When each workout comes up next in the routine, as Routine's and Workouts' rows say it on
/// their last line: the workout up, green, "Today", even when its day was earlier; one to come,
/// in gray, "Thursday" up to six days ahead, "Next Wednesday" a week or more ahead in the
/// calendar's next week, and "Wednesday, Dec 16" past it (`UpNext.dayWords`); VoiceOver, "Up
/// Thursday", "Up next Wednesday", "Up Wednesday, Dec 16"; one the schedule never reaches,
/// "Not scheduled"; one finished today, other than the next, "Done today" in purple, until the
/// day ends. VoiceOver reads the fuller words: "Up next, since Monday", "Up Thursday", "Done
/// today". None at all until the routine has a day chosen and a workout in its order, since
/// before that nothing is scheduled and the line would say so on every row, and none until the
/// log is read. The workout screen's line is the one exception (`screenLine(of:)`): it says
/// "Not scheduled" before a routine is set too, and has the day's time after a day.
struct WorkoutNext {
    /// A workout's line with the time of its day, once Routine's times are set.
    struct Line {
        let next: WorkoutRow.Next
        var time: String?
        let spoken: String

        /// The day and its time as one, "Thursday, 6:00 PM".
        var words: WorkoutRow.Next {
            time.map(next.adding) ?? next
        }
    }

    /// Nil until a routine is set and the log read.
    private let upNext: UpNext?
    /// A routine is set and its log not yet read, so no line can say when.
    private let isWaiting: Bool
    private let days: [Workout.ID: Date]
    private let doneToday: Set<Workout.ID>
    /// The training days, and when each one's workout starts.
    private let plan: Routine
    private let now: Date
    private let calendar: Calendar

    /// The lines as the session's plan reads now (`AppSession.routineOutlook()`).
    init(_ session: AppSession, calendar: Calendar) {
        self.init(session.routineOutlook(), of: session, calendar: calendar)
    }

    /// The lines from `outlook`, the session's plan as read now.
    init(_ outlook: Routine.Outlook, of session: AppSession, calendar: Calendar) {
        let plan = session.routine
        self.plan = plan
        let isSet = !plan.trainingDays.isEmpty && !plan.order.isEmpty
        upNext = isSet ? outlook.upNext : nil
        isWaiting = isSet && upNext == nil
        days = upNext == nil ? [:] : outlook.days
        doneToday = upNext == nil ? [] : Set(outlook.doneToday)
        now = session.now()
        self.calendar = calendar
    }

    /// The line for `id`, and what VoiceOver reads for it; nil with no routine set. The one up
    /// is today's, missed or not; one finished today, other than the next, is done; any other,
    /// the one up included before its day, reads the first day the schedule gives it.
    func line(of id: Workout.ID) -> (next: WorkoutRow.Next, spoken: String)? {
        guard let upNext else { return nil }
        if upNext.workoutID == id, upNext.isUp {
            return (.up("Today"), upNext.line(now: now, calendar: calendar) ?? "Up today")
        }
        if upNext.workoutID != id, doneToday.contains(id) {
            return (.doneToday, "Done today")
        }
        guard let day = days[id] else { return (.notScheduled, "Not scheduled") }
        return coming(on: day)
    }

    /// The workout screen's line for `id`: `line(of:)`, or "Not scheduled" while no day is
    /// chosen or no workout is in the order, since nothing schedules it then. Nil only while a
    /// routine waits for the log, so the line never says "Not scheduled" and then "Today".
    ///
    /// Once Routine's times are set, a day has its own; "Today" only on a training day, since one
    /// missed is up on days off too.
    func screenLine(of id: Workout.ID, locale: Locale) -> Line? {
        if let line = line(of: id) {
            let day = switch line.next {
            case .up: now
            case .coming: days[id]
            case .notScheduled, .doneToday: Date?.none
            }
            return timed(line, on: day, locale: locale)
        }
        return isWaiting ? nil : Line(next: .notScheduled, spoken: "Not scheduled")
    }

    /// The line for `id` in its menu (`WorkoutMenu`): the workout screen's, but for one done
    /// today the next day it comes up, not "Done today" under the day it was done.
    func afterFinish(of id: Workout.ID, locale: Locale) -> Line? {
        guard let line = screenLine(of: id, locale: locale) else { return nil }
        guard line.next == .doneToday else { return line }
        return days[id].map { timed(coming(on: $0), on: $0, locale: locale) }
            ?? Line(next: .notScheduled, spoken: "Not scheduled")
    }

    /// What starting `id` now would be ahead of, where its line gives a later day than today: how
    /// long until it, "In 2 days", since the line above already names the day, and for VoiceOver
    /// "in 2 days". Nil for one up, not scheduled, or done today, which starts as any other.
    func early(for id: Workout.ID, locale: Locale) -> (words: String, spoken: String)? {
        guard case .coming = line(of: id)?.next, let day = days[id] else { return nil }
        func ahead(inSentence: Bool) -> String? {
            UpNext.daysAhead(
                to: day,
                now: now,
                calendar: calendar,
                locale: locale,
                inSentence: inSentence,
            )
        }
        guard let words = ahead(inSentence: false), let spoken = ahead(inSentence: true)
        else { return nil }
        return (words, spoken)
    }

    private func coming(on day: Date) -> (next: WorkoutRow.Next, spoken: String) {
        (
            .coming(UpNext.dayWords(on: day, now: now, calendar: calendar)),
            UpNext.coming(on: day, now: now, calendar: calendar),
        )
    }

    /// `line` with the time `day` has, if any.
    private func timed(
        _ line: (next: WorkoutRow.Next, spoken: String),
        on day: Date?,
        locale: Locale,
    ) -> Line {
        guard let time = day.flatMap({ time(on: $0, locale: locale) })
        else { return Line(next: line.next, spoken: line.spoken) }
        return Line(next: line.next, time: time, spoken: "\(line.spoken), \(time)")
    }

    /// When the workout on `day` starts, as Routine writes it; nil on a day off, and while the
    /// times are the 6:00 AM they start as, which nobody chose.
    private func time(on day: Date, locale: Locale) -> String? {
        let weekday = calendar.component(.weekday, from: day)
        guard plan.times != WorkoutTimes(), plan.trainingDays.contains(weekday) else { return nil }
        return ClockTime(minutes: plan.times.time(on: weekday), locale: locale).whole
    }
}
