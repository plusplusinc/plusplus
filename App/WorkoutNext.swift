import DesignSystem
import Foundation
import Session
import WorkoutStore

/// When each workout comes up next in the routine, as Routine's and Workouts' rows say it on
/// their last line: the workout up, green, "Up today" or "Up next"; one to come, "Up Thursday"
/// within the week and "Up Dec 15" past it; one the schedule never reaches, "Not scheduled".
/// None at all until the routine has a day chosen and a workout in its order, since before that
/// nothing is scheduled and the line would say so on every row, and none until the log is read.
struct WorkoutNext {
    /// Nil until a routine is set and the log read.
    private let upNext: UpNext?
    private let days: [Workout.ID: Date]
    private let now: Date
    private let calendar: Calendar

    init(_ session: AppSession, calendar: Calendar) {
        let plan = session.weekPlan
        let isSet = !plan.trainingDays.isEmpty && !plan.order.isEmpty
        upNext = isSet ? session.upNext : nil
        days = upNext == nil ? [:] : session.nextDays()
        now = session.now()
        self.calendar = calendar
    }

    /// The line for `id`, and what VoiceOver reads for it; nil with no routine set.
    func line(of id: Workout.ID) -> (next: WorkoutRow.Next, spoken: String)? {
        guard let upNext else { return nil }
        if upNext.workoutID == id,
           let short = upNext.line(now: now, calendar: calendar, short: true)
        {
            let spoken = upNext.line(now: now, calendar: calendar) ?? short
            return (upNext.isUp ? .up(short) : .coming(short), spoken)
        }
        guard let day = days[id] else { return (.notScheduled, "Not scheduled") }
        let words = UpNext.coming(on: day, now: now, calendar: calendar)
        return (.coming(words), words)
    }
}
