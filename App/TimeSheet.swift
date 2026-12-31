import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// When a subroutine's workouts start, opened from the times on its card on Routine: one time for
/// every training day, or one for each, picked on its tile, set on a clock's wheel in five-minute
/// steps (`TimeCard`). A time is saved as the wheel settles, or, still turning, as the sheet closes
/// or the app leaves the front, the one it shows then (`WorkoutLauncher` holds off suspension until
/// it is stored); behind the sheet, the card goes to its time's place among the others. The sheet
/// is as tall as what it holds, growing and shrinking with it.
struct TimeSheet: View {
    let session: AppSession
    let id: Subroutine.ID

    /// The day picked on its tile; nil until one is, for the first.
    @State private var pickedDay: Int?
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var times: WorkoutTimes {
        session.routine[id]?.times ?? WorkoutTimes()
    }

    var body: some View {
        FittingSheet(title: "Time") {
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
        }
    }

    private var choice: Binding<WorkoutTimes.Choice> {
        Binding { times.choice } set: { choice in
            withAnimation(reduceMotion ? nil : .tapChange) {
                var new = times
                new.choice = choice
                session.setTimes(new, in: id)
            }
        }
    }

    /// The training days, each with its own time to set; none but while Variable.
    private var days: [DayToggles.Day] {
        guard times.choice == .variable, let subroutine = session.routine[id] else { return [] }
        return DayToggles.week(in: calendar)
            .filter { subroutine.trainingDays.contains($0.weekday) }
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
        withAnimation(reduceMotion ? nil : .snappy) { session.setTimes(new, in: id) }
    }
}

#Preview {
    let session = AppSession(
        workout: Workout(name: "Upper body"),
        store: nil,
        namer: .muscleGroupsOnly,
    )
    TimeSheet(session: session, id: session.routine.first.id)
}
