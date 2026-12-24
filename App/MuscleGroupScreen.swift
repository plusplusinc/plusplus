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
/// with its sets in the period and how it went last time. With no workout for it, a line says so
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
        .navigationDestination(isPresented: isWorkoutPushed) {
            OpenWorkoutScreen(
                session: session,
                namer: namer,
                finishBeats: $finishBeats,
                pushedEnd: $pushedEnd,
            )
        }
        .onAppear { held = nil }
        .onDisappear {
            if session.screen == .groupWorkout(group) {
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

    private var isWorkoutPushed: Binding<Bool> {
        Binding {
            session.screen == .groupWorkout(group)
        } set: { isPushed in
            if !isPushed {
                session.popWorkout()
            }
        }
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

    /// A card's title, over it. Only seen: the card says its own name to VoiceOver.
    private func title(_ text: String) -> some View {
        Text(text)
            .font(.ppRowTitle)
            .foregroundStyle(.pp(.textPrimary))
            .accessibilityHidden(true)
            .padding(.top, Spacing.xl)
            .padding(.bottom, Spacing.sm)
    }

    @ViewBuilder
    private func workoutsPart(_ workouts: [GroupWorkout], saved: [Workout]) -> some View {
        let next = WorkoutNext(session, calendar: calendar)
        title(group.workoutsTitle)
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
                        pushing: .groupWorkout(group),
                    )
                }
            } label: {
                createRow(group.createWorkoutTitle)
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
                    pushing: .groupWorkout(group),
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
        Menu {
            Section("Add to") {
                ForEach(saved) { workout in
                    Button(namer.listedName(of: workout)) {
                        Task {
                            await session.open(
                                workout.id,
                                weightUnit: weightUnit,
                                pushing: .groupWorkout(group),
                                adding: ExerciseFilter(muscleGroups: [group]),
                            )
                        }
                    }
                }
            }
        } label: {
            createRow(group.addToWorkoutTitle)
        }
        .menuOrder(.fixed)
        .buttonStyle(.plain)
        .accessibilityIdentifier("group.add")
    }

    private func createRow(_ title: String) -> some View {
        CreateLabel(title: title, detail: nil)
            .padding(.vertical, Spacing.sm)
            .frame(maxWidth: .infinity, minHeight: Touch.minimum, alignment: .leading)
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func exercisesPart(_ exercises: [GroupExercise]) -> some View {
        title(group.exercisesTitle)
        Card(group.exercisesTitle) {
            ForEach(exercises) { exercise in
                if exercise.id != exercises.first?.id {
                    RowLine()
                }
                SetsRow(
                    exercise.exercise.name,
                    sets: exercise.sets,
                    countText: exercise.sets.localized(locale),
                    figure: exercise.lastFigure(locale: locale),
                    detail: exercise.lastDayText(locale: locale, calendar: calendar),
                    spoken: exercise.spokenText(locale: locale, calendar: calendar),
                )
            }
        }
    }

    private var weightUnit: WeightUnit {
        WeightUnit(region: locale)
    }
}
