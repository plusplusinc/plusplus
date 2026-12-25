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
                times[day] = plan.times.time(on: day)
                    .map { ClockTime(minutes: $0, locale: locale) }
            },
        ) { isSettingTime = true }
            .accessibilityIdentifier("week.time")
    }
}

/// A day chosen on Routine, as its time is listed: "Tue", and VoiceOver, "Tuesday".
struct TrainingDay {
    /// The Calendar weekday number, 1 (Sunday) to 7.
    let weekday: Int
    let short: String
    let name: String

    /// The `chosen` days in the phone's week, as the toggles are.
    static func chosen(_ chosen: Set<Int>, in calendar: Calendar) -> [Self] {
        let short = calendar.shortStandaloneWeekdaySymbols
        return DayToggles.week(in: calendar).filter { chosen.contains($0.weekday) }.map {
            Self(weekday: $0.weekday, short: short[$0.weekday - 1], name: $0.name)
        }
    }
}
