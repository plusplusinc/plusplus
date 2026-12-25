import DesignSystem
import SwiftUI
import WorkoutStore

extension WeekScreen {
    /// When each training day's workout starts, under its toggle; a tap opens the times' sheet.
    var dayTimes: some View {
        let plan = session.weekPlan
        return DayTimes(
            days: DayToggles.week(in: calendar),
            times: plan.trainingDays.reduce(into: [:]) { times, day in
                times[day] = ClockTime(minutes: plan.times.time(on: day), locale: locale)
            },
        ) { isSettingTime = true }
            .accessibilityIdentifier("week.time")
    }
}
