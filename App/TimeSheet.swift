import DesignSystem
import Reminders
import Session
import SwiftUI
import WorkoutStore

/// When workouts start, opened from the times under Routine's days: one time for every training
/// day, or one for each, picked on its tile, set on a clock's wheel in five-minute steps
/// (`TimeCard`); and how long before it a reminder comes (`ReminderCard`). A time is saved as the
/// wheel settles, or, still turning, as the sheet closes or the app leaves the front, the one it
/// shows then (`WorkoutLauncher` holds off suspension until it is stored). iOS asks to allow
/// notifications the first time a reminder is chosen, and only then; refused, the card says so and
/// goes to iOS Settings; so does the card under it, which keeps the workouts coming in Calendar
/// (`CalendarCard`). The sheet is as tall as what it holds, growing and shrinking with it.
struct TimeSheet: View {
    let session: AppSession

    /// The day picked on its tile; nil until one is, for the first.
    @State private var pickedDay: Int?
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var times: WorkoutTimes {
        session.weekPlan.times
    }

    var body: some View {
        FittingSheet(
            title: "Time",
            needsEnd: session.reminders.status == .refused || session.calendar.status == .refused,
        ) {
            VStack(spacing: Spacing.sm) {
                TimeCard(
                    choices: [(.constant, "Constant"), (.variable, "Variable")],
                    selection: choice,
                    days: days.map { day in
                        .init(
                            id: day.weekday,
                            short: calendar.shortStandaloneWeekdaySymbols[day.weekday - 1],
                            name: day.name,
                            time: ClockTime(minutes: time(on: day.weekday), locale: locale),
                        )
                    },
                    picked: Binding { day?.weekday } set: { day in
                        withAnimation(reduceMotion ? nil : .tapChange) { pickedDay = day }
                    },
                    wheel: wheel,
                )
                reminder
                calendarCard
            }
        }
    }

    // MARK: The times

    private var choice: Binding<WorkoutTimes.Choice> {
        Binding { times.choice } set: { choice in
            withAnimation(reduceMotion ? nil : .tapChange) {
                var new = times
                new.choice = choice
                session.setTimes(new)
            }
        }
    }

    /// The training days, each with its own time to set; none but while Variable.
    private var days: [DayToggles.Day] {
        guard times.choice == .variable else { return [] }
        let chosen = session.weekPlan.trainingDays
        return DayToggles.week(in: calendar).filter { chosen.contains($0.weekday) }
    }

    /// The day the wheel sets; nil for them all.
    private var day: DayToggles.Day? {
        days.first { $0.weekday == pickedDay } ?? days.first
    }

    private var wheel: ClockWheel {
        let day = day?.weekday
        return ClockWheel(
            label: self.day?.name ?? "Every training day",
            minutes: time(on: day),
            step: WorkoutTimes.step,
            locale: locale,
        ) { set($0, on: day) }
    }

    private func time(on day: Int?) -> Int {
        day.map(times.time) ?? times.usual
    }

    /// Sets `day`'s own time, or the one for all: whichever the wheel was for, though another
    /// choice was made before it landed.
    private func set(_ time: Int, on day: Int?) {
        var new = times
        if let day {
            new.set(time, on: day)
        } else {
            new.setUsual(time)
        }
        session.setTimes(new)
    }

    // MARK: The reminder

    private var reminder: some View {
        let reminders = session.reminders
        return ReminderCard(
            choices: ReminderLead.allCases.map { lead in
                (lead, lead == .off ? "Off" : "\(lead.rawValue) min before")
            },
            selection: Binding { reminders.shownLead } set: { lead in
                Task { await reminders.choose(lead) }
            },
            isRefused: reminders.status == .refused,
        ) {
            if let settings = URL(string: UIApplication.openNotificationSettingsURLString) {
                openURL(settings)
            }
        }
        .animation(reduceMotion ? nil : .tapChange, value: reminders.shownLead)
        .animation(reduceMotion ? nil : .tapChange, value: reminders.status)
    }

    // MARK: The calendar

    private var calendarCard: some View {
        let calendar = session.calendar
        return CalendarCard(
            isOn: Binding { calendar.isShownOn } set: { isOn in
                Task { await calendar.choose(isOn) }
            },
            isRefused: calendar.status == .refused,
        ) {
            if let settings = URL(string: UIApplication.openSettingsURLString) {
                openURL(settings)
            }
        }
        .animation(reduceMotion ? nil : .tapChange, value: calendar.status)
    }
}

#Preview {
    TimeSheet(session: AppSession(
        workout: Workout(name: "Upper body"),
        store: nil,
        namer: .muscleGroupsOnly,
    ))
}
