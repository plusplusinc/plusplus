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
/// "Not scheduled" before a routine is set too.
struct WorkoutNext {
    /// Nil until a routine is set and the log read.
    private let upNext: UpNext?
    /// A routine is set and its log not yet read, so no line can say when.
    private let isWaiting: Bool
    private let days: [Workout.ID: Date]
    private let doneToday: Set<Workout.ID>
    private let times: WorkoutTimes
    private let now: Date
    private let calendar: Calendar

    /// The lines as the session's plan reads now (`AppSession.weekOutlook()`).
    init(_ session: AppSession, calendar: Calendar) {
        self.init(session.weekOutlook(), of: session, calendar: calendar)
    }

    /// The lines from `outlook`, the session's plan as read now.
    init(_ outlook: WeekPlan.Outlook, of session: AppSession, calendar: Calendar) {
        let plan = session.weekPlan
        let isSet = !plan.trainingDays.isEmpty && !plan.order.isEmpty
        upNext = isSet ? outlook.upNext : nil
        isWaiting = isSet && upNext == nil
        days = upNext == nil ? [:] : outlook.days
        doneToday = upNext == nil ? [] : Set(outlook.doneToday)
        times = plan.times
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
        return (
            .coming(UpNext.dayWords(on: day, now: now, calendar: calendar)),
            UpNext.coming(on: day, now: now, calendar: calendar),
        )
    }

    /// Routine's line for `id`: `line(of:)`, with the time after its day where that day has one,
    /// "Today, 6:00 PM", and VoiceOver, "Up Thursday, 6:00 PM".
    func timedLine(
        of id: Workout.ID,
        locale: Locale,
    ) -> (next: WorkoutRow.Next, spoken: String)? {
        guard let line = line(of: id) else { return nil }
        func time(on day: Date) -> String? {
            times.time(on: calendar.component(.weekday, from: day))
                .map { WorkoutTimes.text(of: $0, locale: locale) }
        }
        switch line.next {
        case let .up(words, _):
            guard let time = time(on: now) else { return line }
            return (.up(words, at: time), "\(line.spoken), \(time)")
        case let .coming(words, _):
            guard let time = days[id].flatMap(time) else { return line }
            return (.coming(words, at: time), "\(line.spoken), \(time)")
        case .notScheduled, .doneToday:
            return line
        }
    }

    /// The workout screen's line for `id`: `line(of:)`, or "Not scheduled" while no day is
    /// chosen or no workout is in the order, since nothing schedules it then. Nil only while a
    /// routine waits for the log, so the line never says "Not scheduled" and then "Today".
    func screenLine(of id: Workout.ID) -> (next: WorkoutRow.Next, spoken: String)? {
        if let line = line(of: id) {
            return line
        }
        return isWaiting ? nil : (.notScheduled, "Not scheduled")
    }
}
