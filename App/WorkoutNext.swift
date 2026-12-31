import DesignSystem
import Foundation
import Session
import WorkoutStore

/// When each workout comes up next in the routine, as Routine's and Workouts' rows say it on
/// their last line: the workout up, green, "Today", even when its day was earlier; one to come,
/// in gray, "Thursday" up to six days ahead, "Next Wednesday" a week or more ahead in the
/// calendar's next week, and "Wednesday, Dec 16" past it (`UpNext.dayWords`); VoiceOver, "Up
/// Thursday", "Up next Wednesday", "Up Wednesday, Dec 16"; one the schedule never reaches,
/// "Not scheduled"; on Routine alone, one finished today, other than the next, "Done today" in
/// purple, until the day ends. VoiceOver reads the fuller words: "Up next, since Monday", "Up
/// Thursday", "Done today". None at all until a subroutine has a day chosen and a workout in its
/// order, since before that nothing is scheduled and the line would say so on every row, and none
/// until the log is read. The workout screen's line is the one exception (`screenLine(of:)`): it
/// says "Not scheduled" before a routine is set too, and has the day's time after a day.
///
/// A workout in several subroutines says one turn, the one a Start of it would count for
/// (`Routine.Outlook.turn(of:startedFrom:)`); on Routine, each card says its own.
struct WorkoutNext {
    /// A workout's line with the time of its day.
    struct Line {
        let next: WorkoutRow.Next
        var time: String?
        let spoken: String

        /// The day and its time as one, "Thursday, 6 PM".
        var words: WorkoutRow.Next {
            time.map(next.adding) ?? next
        }
    }

    private let outlook: Routine.Outlook
    private let openedFrom: Subroutine.ID?
    private let now: Date
    private let calendar: Calendar

    /// The lines as the session's routine reads now (`AppSession.outlook()`), a workout's its
    /// soonest turn, or on the screen of one opened from a subroutine, that one's
    /// (`AppSession.openedFrom`).
    init(_ session: AppSession, openedFrom: Subroutine.ID? = nil, calendar: Calendar) {
        outlook = session.outlook()
        self.openedFrom = openedFrom
        now = session.now()
        self.calendar = calendar
    }

    /// The lines of one card's rows, from `outlook`, `subroutine` as read at `now`.
    init(
        _ outlook: Subroutine.Outlook,
        of subroutine: Subroutine,
        now: Date,
        calendar: Calendar,
    ) {
        self.outlook = Routine.Outlook([.init(subroutine, outlook)], calendar: calendar)
        openedFrom = subroutine.id
        self.now = now
        self.calendar = calendar
    }

    /// The line for `id` on Routine: `line(of:)`, but "Done today" for one finished today, other
    /// than the next, which says why it is at the bottom.
    func routineLine(of id: Workout.ID) -> (next: WorkoutRow.Next, spoken: String)? {
        if outlook.saysWhen, let read = turn(of: id)?.outlook,
           read.upNext?.workoutID != id, read.doneToday.contains(id)
        {
            return (.doneToday, "Done today")
        }
        return line(of: id)
    }

    /// When `id` comes up, done today or not, and what VoiceOver reads for it; nil with no routine
    /// set. The one up is today's, missed or not; any other, the one up included before its day,
    /// reads the first day the schedule gives it.
    func line(of id: Workout.ID) -> (next: WorkoutRow.Next, spoken: String)? {
        guard outlook.saysWhen else { return nil }
        let read = turn(of: id)?.outlook
        if let upNext = read?.upNext, upNext.workoutID == id, upNext.isUp {
            return (.up("Today"), upNext.line(now: now, calendar: calendar) ?? "Up today")
        }
        guard let day = read?.days[id] else { return (.notScheduled, "Not scheduled") }
        return coming(on: day)
    }

    /// The workout screen's line for `id`, and its menu's: `line(of:)`, or "Not scheduled" while no
    /// day is chosen or no workout is in the order, since nothing schedules it then. Nil only while
    /// a routine waits for the log, so the line never says "Not scheduled" and then "Today".
    ///
    /// A day has the time its subroutine gives it; "Today" only on a training day, since one missed
    /// is up on days off too.
    func screenLine(of id: Workout.ID, locale: Locale) -> Line? {
        guard let line = line(of: id) else {
            return outlook.isSet ? nil : Line(next: .notScheduled, spoken: "Not scheduled")
        }
        let turn = turn(of: id)
        let day = switch line.next {
        case .up: now
        case .coming: turn?.outlook.days[id]
        case .notScheduled, .doneToday: Date?.none
        }
        guard let day, let time = turn.flatMap({ time(of: $0.subroutine, on: day, locale: locale) })
        else { return Line(next: line.next, spoken: line.spoken) }
        return Line(next: line.next, time: time, spoken: "\(line.spoken), \(time)")
    }

    /// What starting `id` now would be ahead of, where its line gives a later day than today: how
    /// long until it, "In 2 days", since the line above already names the day, and for VoiceOver
    /// "in 2 days". Nil for one up or not scheduled, which starts as any other.
    func early(for id: Workout.ID, locale: Locale) -> (words: String, spoken: String)? {
        guard case .coming = line(of: id)?.next, let day = turn(of: id)?.outlook.days[id]
        else { return nil }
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

    /// When `subroutine`'s workout on `day` starts, "6 PM" or "6:30 PM"; nil on a day off.
    private func time(of subroutine: Subroutine, on day: Date, locale: Locale) -> String? {
        let weekday = calendar.component(.weekday, from: day)
        guard subroutine.trainingDays.contains(weekday) else { return nil }
        return ClockTime(minutes: subroutine.times.time(on: weekday), locale: locale).short
    }

    /// The subroutine whose turn `id`'s lines say.
    private func turn(of id: Workout.ID) -> Routine.Outlook.Part? {
        outlook.turn(of: id, startedFrom: openedFrom)
    }
}
