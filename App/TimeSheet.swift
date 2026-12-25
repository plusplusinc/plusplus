import DesignSystem
import Reminders
import Session
import SwiftUI
import WorkoutStore

/// When workouts start, opened from the times under Routine's days: None, one time for every
/// training day, or one for each, picked on its tile, set on a clock's wheel in five-minute steps
/// (`TimeCard`); and, once there is a time, how long before it a reminder comes (`ReminderCard`).
/// None to a time brings back the times last set, or starts at 6:00 PM. A time is saved as the
/// wheel settles, or, still turning, as the sheet closes or the app leaves the front, the one it
/// shows then (`WorkoutLauncher` holds off suspension until it is stored). iOS asks to allow
/// notifications the first time a reminder is chosen, and only then; refused, the card says so and
/// goes to iOS Settings. The sheet is as tall as what it holds, growing and shrinking with it.
struct TimeSheet: View {
    let session: AppSession

    /// The day picked on its tile; nil until one is, for the first.
    @State private var pickedDay: Int?
    @Environment(\.locale) private var locale
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var times: WorkoutTimes {
        session.weekPlan.times
    }

    var body: some View {
        let isTimed = times.choice != .none
        FittingSheet(
            title: "Time",
            needsEnd: isTimed && session.reminders.status == .refused,
        ) {
            VStack(spacing: Spacing.sm) {
                TimeCard(
                    choices: [(.none, "None"), (.constant, "Constant"), (.variable, "Variable")],
                    selection: choice,
                    days: days.map { day in
                        .init(
                            id: day.weekday,
                            short: day.short,
                            name: day.name,
                            time: ClockTime(minutes: time(on: day.weekday), locale: locale),
                        )
                    },
                    picked: Binding { day?.weekday } set: { day in
                        withAnimation(reduceMotion ? nil : .tapChange) { pickedDay = day }
                    },
                    wheel: isTimed ? wheel : nil,
                )
                if isTimed {
                    reminder
                        .transition(.opacity)
                }
            }
        }
    }

    // MARK: The times

    private var choice: Binding<WorkoutTimes.Choice> {
        Binding { times.choice } set: { choice in
            withAnimation(reduceMotion ? nil : .tapChange) {
                var new = times
                new.choose(choice)
                session.setTimes(new)
            }
        }
    }

    /// The training days, each with its own time to set; none but while Variable. With no day
    /// chosen, Variable sets the one they would all take.
    private var days: [TrainingDay] {
        times.choice == .variable
            ? TrainingDay.chosen(session.weekPlan.trainingDays, in: .current) : []
    }

    /// The day the wheel sets; nil for them all.
    private var day: TrainingDay? {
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
        day.flatMap(times.time) ?? times.usual ?? WorkoutTimes.start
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
}

#Preview {
    TimeSheet(session: AppSession(
        workout: Workout(name: "Upper body"),
        store: nil,
        namer: .muscleGroupsOnly,
    ))
}
