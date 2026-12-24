import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// An exercise's own screen, pushed onto a muscle group's from its row there: every time it was
/// done, and a way to do it again. Its name is the bar's inline title, with Log's period
/// trailing.
///
/// At the top, its sets in the period, the number purple, and when it was last done. Then a green
/// row that offers the saved workouts without it in the system's menu: the one picked opens and
/// the exercise goes in at its end, as one picked in Add exercise does, back returning here; with
/// every workout holding it already, the row goes. Last, each time it was done, newest first, a
/// row as an opened workout's is (`LogRow`): the day, the change from the time before, the
/// figures, and the workout it was in. The rows are not controls.
struct ExerciseHistoryScreen: View {
    let id: Exercise.ID
    let group: MuscleGroup
    let session: AppSession
    let namer: WorkoutNamer
    @Binding var finishBeats: FinishBeats
    /// End asked on the workout pushed over this, whose dialog Log shows outside the stack.
    @Binding var pushedEnd: EndChoices?

    /// The saved workouts as a push left them (`AppSession.listed(heldWhilePushed:)`).
    @State private var held: [Workout]?
    @Environment(\.locale) private var locale

    var body: some View {
        let exercise = session.exercises.exercise(id: id)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let log = session.log, let exercise {
                    content(
                        exercise,
                        log.record(
                            of: exercise,
                            in: session.exercises,
                            now: session.now(),
                            calendar: calendar,
                        ),
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.md)
            .padding(.bottom, Spacing.xl)
        }
        .background { Color.pp(.background).ignoresSafeArea() }
        .modifier(GroupWorkoutPush(
            page: page,
            session: session,
            namer: namer,
            finishBeats: $finishBeats,
            pushedEnd: $pushedEnd,
        ))
        .onAppear { held = nil }
        .onDisappear {
            if session.screen.isPushed {
                held = session.listed
            }
        }
        .navigationTitle(exercise?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                LogPeriodText(session: session)
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }

    private var page: AppSession.GroupPage {
        AppSession.GroupPage(group, exercise: id)
    }

    private var calendar: Calendar {
        .current
    }

    @ViewBuilder
    private func content(_ exercise: Exercise, _ record: ExerciseRecord) -> some View {
        let addable = session.listed(heldWhilePushed: held).filter { workout in
            !workout.exercises.contains { $0.exercise.id == id }
        }
        SetsSummary(text: record.summaryText(locale: locale), sets: record.sets)
        if !addable.isEmpty {
            Card("Add") {
                AddToWorkoutMenu(title: "Add to a workout", workouts: addable, namer: namer) {
                    add(exercise, to: $0)
                }
            }
            .padding(.top, Spacing.md)
        }
        if !record.times.isEmpty {
            CardTitle("Every time")
            SpokenHeader("Every time")
            ForEach(record.times) { time in
                LogRow(
                    time.dayText(locale: locale, calendar: calendar),
                    tag: LogScreen.tag(time.change, locale: locale),
                    figures: time.exercise.figures(locale: locale),
                    detail: time.detailText(locale: locale),
                    spoken: time.spokenText(locale: locale, calendar: calendar),
                )
                .overlay(alignment: .bottom) { RowLine() }
            }
        }
    }

    private func add(_ exercise: Exercise, to workout: Workout.ID) {
        Task {
            await session.open(
                workout,
                weightUnit: WeightUnit(region: locale),
                pushing: .groupWorkout(page),
                adding: .exercise(exercise),
            )
        }
    }
}
