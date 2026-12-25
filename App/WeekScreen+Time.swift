import DesignSystem
import SwiftUI
import WorkoutStore

extension WeekScreen {
    /// When workouts start, between the days and the order: the time most days share, and the
    /// training days that have another.
    var timeRow: some View {
        let times = session.weekPlan.times
        let usual = times.usual(among: session.weekPlan.trainingDays)
        let isByDay = times.choice == .variable
        return TimeRow(
            time: usual.map { WorkoutTimes.text(of: $0, locale: locale) },
            differing: isByDay ? trainingDays.compactMap { day in
                times.time(on: day.weekday).flatMap { time in
                    time == usual ? nil : TimeRow.Day(
                        name: day.short,
                        spokenName: day.name,
                        time: WorkoutTimes.text(of: time, locale: locale),
                    )
                }
            } : [],
            isByDay: isByDay,
        ) { isSettingTime = true }
            .accessibilityIdentifier("week.time")
    }

    private var trainingDays: [TrainingDay] {
        TrainingDay.chosen(session.weekPlan.trainingDays, in: calendar)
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
