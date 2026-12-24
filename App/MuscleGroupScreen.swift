import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A muscle group's own screen, pushed onto Log from its Balance row: what was done for it. The
/// group is the bar's inline title, with Log's period trailing.
///
/// At the top, its sets in the period, the number purple, and when it was last trained. Under them,
/// one button, "Leg workouts" with the drawer's Workouts icon, goes to Workouts with the group
/// chosen in its Muscle filter, the way Log's Go to Workouts does; it is above the list so a long
/// one doesn't push it away, and the same with no workout for the group. Then the exercises done
/// that work the group, under the workout each was in, newest first (`DoneWorkout`), which opens
/// that workout, pushed over this; none with nothing done in the period.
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
                    Text(summary(of: detail.recency))
                        .font(.ppRowDetail)
                        .foregroundStyle(.pp(.textSecondary))
                    Button(action: onSeeWorkouts) {
                        LinkRow(group.workoutsTitle, systemImage: "checklist")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("group.workouts")
                    .padding(.top, Spacing.md)
                    ForEach(detail.workouts) { workout in
                        workoutButton(workout)
                            .padding(.top, Spacing.lg)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.md)
            .padding(.bottom, Spacing.xl)
        }
        .background { Color.pp(.background).ignoresSafeArea() }
        .navigationDestination(item: pushedWorkoutSession) { id in
            if let log = session.log, let workoutSession = log.workoutSession(id: id) {
                WorkoutSessionScreen(
                    workoutSession: workoutSession,
                    log: log,
                    exercises: session.exercises,
                )
            }
        }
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

    private var pushedWorkoutSession: Binding<WorkoutSession.ID?> {
        Binding {
            if case .workoutSession(let id, from: group) = session.screen { id } else { nil }
        } set: { id in
            if id == nil {
                session.popWorkoutSession()
            }
        }
    }

    private func workoutButton(_ workout: GroupWorkout) -> some View {
        let name = LogScreen.name(of: workout.workoutSession)
        return Button {
            session.openWorkoutSession(workout.id, from: group)
        } label: {
            DoneWorkout(
                name,
                day: workout.workoutSession.dayText(locale: locale, calendar: calendar),
                exercises: workout.exercises.map { exercise in
                    DoneWorkout.Exercise(
                        id: exercise.id,
                        name: exercise.name,
                        sets: exercise.setsText(locale: locale),
                    )
                },
                spoken: workout.spokenText(name: name, locale: locale, calendar: calendar),
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("group.workout")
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
