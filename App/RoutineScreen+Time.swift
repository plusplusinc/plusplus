import DesignSystem
import SwiftUI
import WorkoutStore

extension RoutineScreen {
    /// When each training day's workout starts, under its toggle; a tap opens the times' sheet.
    var dayTimes: some View {
        DayTimes(
            days: DayToggles.week(in: calendar),
            times: subroutine.trainingDays.reduce(into: [:]) { times, day in
                times[day] = ClockTime(minutes: subroutine.times.time(on: day), locale: locale)
            },
        ) { isSettingTime = true }
            .accessibilityIdentifier("routine.time")
    }
}
