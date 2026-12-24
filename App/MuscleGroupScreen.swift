import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A muscle group's own screen, pushed onto Log from its Balance row: how it has been going, then
/// what can be done about it. The group is the bar's inline title, with Log's period trailing.
///
/// At the top, its sets in the period, the number purple, and when it was last trained; then the
/// same sets as a bar for each week (`WeekBars`). Next, the workouts with an exercise for it, the
/// soonest up first, each naming those exercises, so why it is listed is on the row; a tap pushes
/// the workout, and back returns here. Under them, two green rows: one offers the saved workouts
/// in the system's menu, and the one picked opens with Add exercise up on this group; the other
/// makes a new workout the same way. Last, its exercises, from those workouts and the log, each
/// with its sets in the period and how it went last time; a tap pushes the exercise's own screen
/// (`ExerciseHistoryScreen`). With no workout for it, a line says so
/// over the two rows; with no exercise, that part goes.
struct MuscleGroupScreen: View {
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
        let workouts = session.listed(heldWhilePushed: held)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let log = session.log {
                    let detail = log.detail(
                        of: group,
                        workouts: workouts,
                        in: session.exercises,
                        now: session.now(),
                        calendar: calendar,
                    )
                    progress(detail)
                    workoutsPart(detail.workouts, saved: workouts)
                    if !detail.exercises.isEmpty {
                        exercisesPart(detail.exercises)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.md)
            .padding(.bottom, Spacing.xl)
        }
        .background { Color.pp(.background).ignoresSafeArea() }
        .navigationDestination(item: pushedExercise) { id in
            ExerciseHistoryScreen(
                id: id,
                group: group,
                session: session,
                namer: namer,
                finishBeats: $finishBeats,
                pushedEnd: $pushedEnd,
            )
        }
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

    private var page: AppSession.GroupPage {
        AppSession.GroupPage(group)
    }

    /// The exercise's screen pushed over this, there under a workout pushed over it in turn.
    private var pushedExercise: Binding<Exercise.ID?> {
        Binding {
            switch session.screen {
            case let .group(page), let .groupWorkout(page): page.exercise
            default: nil
            }
        } set: { id in
            if let id {
                session.openGroup(AppSession.GroupPage(group, exercise: id))
            } else {
                session.popGroupExercise()
            }
        }
    }

    @ViewBuilder
    private func progress(_ detail: GroupDetail) -> some View {
        SetsSummary(
            text: detail.recency.summaryText(locale: locale),
            sets: detail.recency.sets,
        )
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

    @ViewBuilder
    private func workoutsPart(_ workouts: [GroupWorkout], saved: [Workout]) -> some View {
        let next = WorkoutNext(session, calendar: calendar)
        CardTitle(group.workoutsTitle)
        Card(group.workoutsTitle) {
            if workouts.isEmpty {
                Text(group.noWorkoutsText)
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
                    .padding(.vertical, Spacing.md)
                RowLine()
            }
            ForEach(soonestFirst(workouts, next: next)) { item in
                workoutRow(item, next: next)
                RowLine()
            }
            if !saved.isEmpty {
                addMenu(saved)
                RowLine()
            }
            Button {
                Task {
                    await session.startNew(
                        from: WorkoutFilter(muscleGroups: [group]),
                        pushing: .groupWorkout(page),
                    )
                }
            } label: {
                CreateRow(title: group.createWorkoutTitle)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("group.create")
        }
    }

    /// The soonest up first, then those on no day, a tie in the list's order.
    private func soonestFirst(_ workouts: [GroupWorkout], next: WorkoutNext) -> [GroupWorkout] {
        workouts
            .map { (workout: $0, day: next.day(of: $0.id) ?? .distantFuture) }
            .enumerated()
            .sorted { ($0.element.day, $0.offset) < ($1.element.day, $1.offset) }
            .map(\.element.workout)
    }

    private func workoutRow(_ item: GroupWorkout, next: WorkoutNext) -> some View {
        let name = namer.listedName(of: item.workout)
        let exercises = item.exercisesText(locale: locale)
        let line = next.line(of: item.id)
        return Button {
            Task {
                await session.open(
                    item.id,
                    weightUnit: weightUnit,
                    pushing: .groupWorkout(page),
                )
            }
        } label: {
            TrainedByRow(
                name,
                exercises: exercises,
                next: line?.next,
                spoken: [name, exercises, line?.spoken].compactMap(\.self).joined(separator: ", "),
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("group.workout")
    }

    /// The saved workouts, any of them, in the system's menu: the one picked opens with Add
    /// exercise coming up on this group.
    private func addMenu(_ saved: [Workout]) -> some View {
        AddToWorkoutMenu(title: group.addToWorkoutTitle, workouts: saved, namer: namer) { id in
            Task {
                await session.open(
                    id,
                    weightUnit: weightUnit,
                    pushing: .groupWorkout(page),
                    adding: .from(ExerciseFilter(muscleGroups: [group])),
                )
            }
        }
    }

    @ViewBuilder
    private func exercisesPart(_ exercises: [GroupExercise]) -> some View {
        CardTitle(group.exercisesTitle)
        Card(group.exercisesTitle) {
            ForEach(exercises) { exercise in
                if exercise.id != exercises.first?.id {
                    RowLine()
                }
                Button {
                    session.openGroup(AppSession.GroupPage(group, exercise: exercise.id))
                } label: {
                    SetsRow(
                        exercise.exercise.name,
                        sets: exercise.sets,
                        setsText: exercise.setsText(locale: locale),
                        figure: exercise.lastFigure(locale: locale),
                        detail: exercise.lastDayText(locale: locale, calendar: calendar),
                        spoken: exercise.spokenText(locale: locale, calendar: calendar),
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("group.exercise")
            }
        }
    }

    private var weightUnit: WeightUnit {
        WeightUnit(region: locale)
    }
}
