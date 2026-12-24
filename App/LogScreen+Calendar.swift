import DesignSystem
import Session
import SwiftUI
import WorkoutStore

// What stays put at the top of Log: the month, with the count of every workout across from it, and
// the calendar, whose weeks go back to the first of them. The days it shows are named in the bar
// (`rangeText`).

extension LogScreen {
    /// The weeks the calendar shows at once: at the accessibility sizes fewer, so the workouts
    /// under it keep their room.
    var weekCount: Int {
        dynamicTypeSize.isAccessibilitySize ? 2 : LogWeeks.leastCount
    }

    /// The Apple Health prompt while there is one, the month and count, and the calendar.
    func header(_ log: WorkoutLog) -> some View {
        let weeks = log.weeks(now: now, calendar: calendar)
        let healthPrompt = session.healthPrompt
        return VStack(alignment: .leading, spacing: 0) {
            if healthPrompt != .nothing {
                healthPromptSlot(healthPrompt)
                    .padding(.bottom, Spacing.lg)
                    .transition(
                        reduceMotion
                            ? AnyTransition.fade
                            : AnyTransition(.cutAway),
                    )
            }
            // Stacked at the accessibility sizes, where the two don't fit side by side.
            let isStacked = dynamicTypeSize.isAccessibilitySize
            let layout = isStacked
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
            layout {
                month(weeks)
                if !isStacked {
                    Spacer(minLength: 0)
                }
                workoutSessionCount(log)
            }
            .padding(.bottom, Spacing.md)
            DayCalendar(
                initials: weeks.weekdayInitials,
                weeks: weeks.starts,
                count: weekCount,
                first: $firstWeek,
            ) { start in
                weeks.days(from: start).map { day in
                    DayGrid.Square(
                        id: day.date,
                        number: weeks.dayNumber(day, locale: locale),
                        isDone: day.hasWorkoutSession,
                        isToday: day.isToday,
                        isShown: !day.isAfterToday,
                        spoken: weeks.spokenDay(day, locale: locale),
                    )
                }
            }
        }
    }

    /// The month the calendar shows, or the two it crosses, changing at once as it scrolls.
    private func month(_ weeks: LogWeeks) -> some View {
        Text(weeks.monthText(from: firstWeek, count: weekCount, locale: locale))
            .font(.ppRowTitle)
            .foregroundStyle(.pp(.textPrimary))
            .contentTransition(.identity)
            .geometryGroup()
            .accessibilityAddTraits(.isHeader)
    }

    /// "9 workouts", its number in purple, a heading for VoiceOver's rotor.
    private func workoutSessionCount(_ log: WorkoutLog) -> some View {
        let number = log.workoutSessions.count.localized(locale)
        var text = AttributedString.monoNumbers(
            log.countText(locale: locale),
            font: .ppRowDetailNumber,
        )
        if let range = text.range(of: number) {
            text[range].foregroundColor = .pp(.done)
        }
        return Text(text)
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            // Its words change at once and move with the calendar under them: crossfaded as the
            // Apple Health card's room closes, the new words were drawn where the count was
            // going, over the card, and the old ones where it had been.
            .contentTransition(.identity)
            .geometryGroup()
            .accessibilityAddTraits(.isHeader)
    }

    /// Moves the calendar to the weeks of the workouts in view as the list scrolls
    /// (`LogWeeks.first(showing:of:count:)`). A calendar scrolled by hand stays where it was put
    /// until the list next scrolls a workout in or out, or the calendar's weeks change.
    func follow(_ inView: [WorkoutSession.ID], in log: WorkoutLog) {
        let week = log.weeks(now: now, calendar: calendar)
            .first(showing: Set(inView), of: log.workoutSessions, count: weekCount)
        guard let week, week != firstWeek else { return }
        withAnimation(reduceMotion ? nil : .scroll) {
            firstWeek = week
        }
    }

    /// The days the calendar shows, trailing in the bar, changing as it scrolls. Always there,
    /// empty until the log is read, so the bar never puts the item in or takes it out. Its
    /// numbers are set in SF Mono, but the bar draws a system font's monospaced design in the
    /// default one, in a run, a text of its own, or a `UIFont`, so they show in SF Pro; only a
    /// named font kept its face.
    var rangeText: some View {
        let weeks = session.log?.leavingOut(arriving).weeks(now: now, calendar: calendar)
        let text = weeks?.rangeText(from: firstWeek, count: weekCount, locale: locale) ?? ""
        let spoken = weeks?.spokenRange(from: firstWeek, count: weekCount, locale: locale) ?? ""
        return Text(AttributedString.monoNumbers(text, font: .ppRowDetailNumber))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .lineLimit(1)
            .fixedSize()
            .contentTransition(.identity)
            .accessibilityLabel(spoken)
            .accessibilityShown(weeks != nil)
            .hiddenBehindDrawer()
    }
}
