import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A muscle group's own screen, pushed onto Log from its Balance row: how it has been going, then
/// the way to its workouts. The group is the bar's inline title, with Log's period trailing.
///
/// At the top, its sets in the period, the number purple, and when it was last trained; then the
/// same sets as a bar for each week (`WeekBars`). Under them, one button, "Leg workouts" with the
/// drawer's Workouts icon, goes to Workouts with the group chosen in its Muscle filter, the way
/// Log's Go to Workouts does. It is the same with no workout for the group.
struct MuscleGroupScreen: View {
    let group: MuscleGroup
    let session: AppSession
    /// Goes to Workouts, narrowed to the group.
    let onSeeWorkouts: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let log = session.log {
                    let detail = log.detail(
                        of: group,
                        in: session.exercises,
                        now: session.now(),
                        calendar: calendar,
                    )
                    progress(detail)
                    Button(action: onSeeWorkouts) {
                        LinkRow(group.workoutsTitle, systemImage: "checklist")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("group.workouts")
                    .padding(.top, Spacing.xl)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.md)
            .padding(.bottom, Spacing.xl)
        }
        .background { Color.pp(.background).ignoresSafeArea() }
        .navigationTitle(group.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                LogPeriodText(session: session)
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }

    private var calendar: Calendar {
        .current
    }

    @ViewBuilder
    private func progress(_ detail: GroupDetail) -> some View {
        Text(summary(of: detail.recency))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .padding(.bottom, Spacing.md)
        WeekBars(weeks: detail.weeks.map { week in
            WeekBars.Week(
                id: week.firstDay,
                sets: week.sets,
                countText: week.sets.localized(locale),
                label: week.labelText(locale: locale, calendar: calendar),
                spoken: week.spokenText(locale: locale, calendar: calendar),
            )
        })
    }

    /// "3 sets · Last trained 16 days ago", the count purple once there is one.
    private func summary(of recency: GroupRecency) -> AttributedString {
        let sets = recency.sets.localized(locale)
        var text = AttributedString.monoNumbers(
            recency.summaryText(locale: locale),
            font: .ppRowDetailNumber,
        )
        if recency.sets > 0, let range = text.range(of: sets) {
            text[range].foregroundColor = .pp(.done)
        }
        return text
    }
}
