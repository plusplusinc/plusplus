import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A finished workout session, pushed onto Log or a muscle group's screen, read-only: its
/// workout's name as it was, centered in the bar as its inline title beside the system's back
/// button; its day, length, and sets, then its exercises in the order done, each with its rounds'
/// figures in purple, the change from the time before it was done (a gain in green, anything else
/// in gray), and a quiet line for one done a side at a time or a set short of its plan.
struct WorkoutSessionScreen: View {
    let workoutSession: WorkoutSession
    let log: WorkoutLog
    let exercises: ExerciseList

    @Environment(\.locale) private var locale

    var body: some View {
        let rows = log.exercises(of: workoutSession, in: exercises)
        let sets = workoutSession.setsDone
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(AttributedString.monoNumbers(
                    workoutSession.logLine(sets: sets, locale: locale),
                    font: .ppRowDetailNumber,
                ))
                .font(.ppRowDetail)
                .foregroundStyle(.pp(.textSecondary))
                .accessibilityLabel(workoutSession.spokenLogLine(sets: sets, locale: locale))
                // The first exercise's own room (`LogRow`) parts it from the line, as Diff's
                // first row is parted from its line.
                ForEach(rows, id: \.exercise.id) { row in
                    LogRow(
                        row.exercise.name,
                        tag: LogScreen.tag(row.change, locale: locale),
                        figures: row.exercise.figures(locale: locale),
                        detail: row.exercise.detail(locale: locale),
                        spoken: row.exercise.spoken(change: row.change, locale: locale),
                    )
                    .overlay(alignment: .bottom) { RowLine() }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.md)
            .padding(.bottom, Spacing.xl)
        }
        .background { Color.pp(.background).ignoresSafeArea() }
        .navigationTitle(LogScreen.name(of: workoutSession))
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension View {
    /// Pushes the finished workout session `item` names, as the session's log has it.
    func workoutSessionDestination(
        item: Binding<WorkoutSession.ID?>,
        in session: AppSession,
    ) -> some View {
        navigationDestination(item: item) { id in
            if let log = session.log, let workoutSession = log.workoutSession(id: id) {
                WorkoutSessionScreen(
                    workoutSession: workoutSession,
                    log: log,
                    exercises: session.exercises,
                )
            }
        }
    }
}
