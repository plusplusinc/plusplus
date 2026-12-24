import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A finished workout, the same page in both the places it shows: right after Finish
/// (`FinishedScreen`), where what differed from the plan can change next time's, and opened from
/// Log, where the plan is only told.
///
/// From the top: its name and when it was; its length, sets, and average heart rate, large; its
/// heart rate, where there is any, tied to the list under it (`HeartRateScroll`): the Watch's own
/// right after Finish, else what Apple Health has of it, or in Log a line that offers to ask; and
/// each exercise once, in the order done, with the change since the last
/// time it was done, what was done in purple, and a tap to its sets (`ExerciseSetsScreen`).
///
/// Under an exercise done off its plan, after Finish, are next time's numbers (`NextTime`); in
/// Log, a gray line says what was planned, an arrow which way it went. Green is over; yellow,
/// under. After Finish, an exercise with no set done is named at the end; Log can't know of one.
struct FinishedWorkoutView: View {
    /// Where it shows.
    enum Place {
        case afterFinish
        case log
    }

    let session: AppSession
    let id: WorkoutSession.ID
    let place: Place
    /// The workout last finished (`AppSession.finished`), handed over rather than read here: this
    /// page sometimes missed a change that came within its first frames, as heart rate from the
    /// Watch can, though the screen around it was told.
    let finished: FinishedWorkout?
    /// Whether all but the name has come in.
    var hasArrived = true

    @State private var opened: OpenedExercise?
    @State private var openNumber: NextNumber?
    /// What Apple Health has, read as the page shows and gone with it.
    @State private var fromHealth = HealthHeartRate.nothing
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var isNameFocused: Bool
    @Environment(\.locale) private var locale

    /// Right after Finish there is no way back, so nothing for a bar to hold: without one, the
    /// heart rate stays right under the status bar.
    private var hasBar: Bool {
        place == .log
    }

    /// The room of the bar that isn't there, which keeps the name where it is with one.
    private static let barHeight: CGFloat = 54

    /// The exercise whose sets are pushed.
    private struct OpenedExercise: Hashable, Identifiable {
        let id: Exercise.ID
    }

    var body: some View {
        // Kept by the session through the trip to Log, so what shows never blanks as it goes.
        if let workoutSession = session.finishedWorkoutSession(id) {
            content(workoutSession)
                .navigationDestination(item: $opened) { exercise in
                    ExerciseSetsScreen(
                        session: session,
                        id: id,
                        exerciseID: exercise.id,
                        place: place,
                        heartRate: heartRate(of: workoutSession),
                    )
                }
                // Again on coming back to the app, as from allowing it in the Health app.
                .task(id: scenePhase == .active) {
                    guard scenePhase == .active else { return }
                    await readHealth(workoutSession)
                }
        }
    }

    private func readHealth(_ workoutSession: WorkoutSession) async {
        let read = await session.healthHeartRate(of: workoutSession)
        guard !Task.isCancelled else { return }
        fromHealth = read
    }

    /// The Watch's readings right after its finish, else Apple Health's.
    private func heartRate(of workoutSession: WorkoutSession) -> FinishedWorkout? {
        if let finished = finished?.heartRate(of: workoutSession) {
            return finished
        }
        guard case let .readings(readings) = fromHealth else { return nil }
        // Only its heart rate is read, and that needs no plan.
        var finished = FinishedWorkout(workoutSession: workoutSession, workout: Workout())
        finished.take(readings)
        return finished
    }

    /// In Log alone: right after Finish the page has its own things to ask.
    private func offer(_ workoutSession: WorkoutSession) -> some View {
        QuietOffer("Show heart rate from Apple Health", symbol: "heart") {
            Task {
                await session.askForHeartRate()
                await readHealth(workoutSession)
            }
        }
    }

    private func content(_ workoutSession: WorkoutSession) -> some View {
        let heartRate = heartRate(of: workoutSession)
        let logged = workoutSession.loggedExercises(in: session.exercises)
        let changes = session.log.map { log in
            Dictionary(
                log.exercises(of: workoutSession, in: session.exercises)
                    .map { ($0.exercise.id, $0.change) },
            ) { first, _ in first }
        } ?? [:]
        let beats = heartRate?.exerciseHeartRates() ?? [:]
        return HeartRateScroll(heartRate.flatMap {
            HeartRateTrace($0, exercises: logged, beats: beats, locale: locale)
        }) {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                title(workoutSession)
                figures(workoutSession, averageBeats: heartRate?.heartRateLine?.average)
                    .opacity(hasArrived ? 1 : 0)
                if place == .log, heartRate == nil, fromHealth == .offers {
                    offer(workoutSession)
                }
            }
            // Where the workout's own title sits.
            .padding(.top, RailRowMetrics.verticalInset + (hasBar ? 0 : Self.barHeight))
        } rows: {
            VStack(alignment: .leading, spacing: 0) {
                heading(workoutSession, tells: tellsChange(changes))
                ForEach(logged) { exercise in
                    row(exercise, change: changes[exercise.id], beats: beats[exercise.id])
                }
                if place == .afterFinish,
                   let notDone = finished?.notDoneText(locale: locale)
                {
                    Text(notDone)
                        .font(.ppRowDetail)
                        .foregroundStyle(.pp(.textSecondary))
                        .padding(.top, Spacing.md)
                }
            }
            .padding(.bottom, Spacing.lg)
            .opacity(hasArrived ? 1 : 0)
        }
        .background { Color.pp(.background).ignoresSafeArea() }
        // Named for the back button's menu, its place in the bar empty: the name is the page's.
        .navigationTitle(LogScreen.name(of: workoutSession))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbarVisibility(hasBar ? .automatic : .hidden, for: .navigationBar)
        .onAppear {
            // Once: back from an exercise's sets, VoiceOver stays where it was.
            if place == .afterFinish, !hasArrived {
                isNameFocused = true
            }
        }
    }

    private func title(_ workoutSession: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(LogScreen.name(of: workoutSession))
                .ppScreenTitleFont()
                .foregroundStyle(.pp(.textPrimary))
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isNameFocused)
            Text(AttributedString.monoNumbers(
                workoutSession.whenText(locale: locale),
                font: .ppRowDetailNumber,
            ))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .accessibilityLabel(workoutSession.whenText(isSpoken: true, locale: locale))
            .opacity(hasArrived ? 1 : 0)
        }
    }

    private func figures(_ workoutSession: WorkoutSession, averageBeats: Int?) -> some View {
        let length = workoutSession.lengthFigure(locale: locale)
        let sets = workoutSession.setsDone
        return WorkoutFigures(
            length: .init(length.number, length.unit),
            sets: .init(
                sets.formatted(.number.locale(locale)),
                sets == 1 ? "set" : "sets",
            ),
            heartRate: averageBeats.map {
                .init($0.formatted(.number.locale(locale)), "avg bpm")
            },
            spoken: workoutSession.spokenFigures(averageBeats: averageBeats, locale: locale),
        )
    }

    /// Whether any exercise was done before, for its change to be since something.
    private func tellsChange(_ changes: [Exercise.ID: Change]) -> Bool {
        changes.values.contains { $0 != .first && $0 != .changed }
    }

    private func heading(_ workoutSession: WorkoutSession, tells: Bool) -> some View {
        let isAfter = place == .afterFinish
        return ExercisesHeading(
            workoutSession.exercisesText(locale: locale),
            note: isAfter && finished?.isAsPlanned == true ? "all as planned" : nil,
            trailing: tells ? "Since last time" : nil,
        )
        .padding(.bottom, Spacing.sm)
        .overlay(alignment: .bottom) { RowLine() }
    }

    private func row(
        _ exercise: LoggedExercise,
        change: Change?,
        beats: ExerciseHeartRate?,
    ) -> some View {
        let next = place == .afterFinish
            ? finished?.differences(of: exercise.id, locale: locale) ?? [] : []
        // Told even after Finish where there is no next time to set, as for an exercise since
        // taken out of the workout.
        let offPlan = next.isEmpty ? exercise.offPlan(locale: locale) : nil
        let spoken = exercise.spoken(change: change, showsPlan: offPlan != nil, locale: locale)
        return VStack(alignment: .leading, spacing: 0) {
            LogRow(
                exercise.name,
                tag: change.flatMap { LogScreen.tag($0, locale: locale) },
                figures: exercise.doneText(locale: locale),
                detail: offPlan?.text,
                standings: (offPlan?.isMore == true ? [.more] : [])
                    + (offPlan?.isLess == true ? [.less] : []),
                spoken: beats.map { "\(spoken). \($0.spoken(locale: locale))" } ?? spoken,
            ) { opened = OpenedExercise(id: exercise.id) }
                .heartRateMark(exercise.id)
            if let finished, !next.isEmpty {
                NextTime(
                    session: session,
                    finished: finished,
                    differences: next,
                    open: $openNumber,
                )
                // Clear of the mark on the row over it.
                .padding(.top, Spacing.sm)
                .padding(.bottom, Spacing.md)
            }
        }
        .overlay(alignment: .bottom) { RowLine() }
        .heartRateRow(exercise.id)
    }
}

extension FinishedWorkout {
    /// The workout just finished with its heart rate, where `workoutSession` is it: the Watch's
    /// readings are only kept in memory, until the next finish.
    fileprivate func heartRate(of workoutSession: WorkoutSession) -> FinishedWorkout? {
        guard self.workoutSession.id == workoutSession.id, !heartRates.isEmpty else { return nil }
        var finished = self
        finished.workoutSession = workoutSession
        return finished
    }
}

extension HeartRateTrace {
    /// `finished`'s heart rate with the sets of `exercises` on it, and what each drove, `beats`;
    /// nil with too little of it to draw.
    init?(
        _ finished: FinishedWorkout,
        exercises: [LoggedExercise],
        beats: [Exercise.ID: ExerciseHeartRate],
        locale: Locale,
    ) {
        guard let line = finished.heartRateLine else { return nil }
        self.init(
            runs: line.runs.map { $0.map(CGPoint.init) },
            highest: line.highest.formatted(.number.locale(locale)),
            lowest: line.lowest == line.highest ? nil
                : line.lowest.formatted(.number.locale(locale)),
            marks: finished.heartRateSets(of: exercises, on: line, locale: locale)
                .enumerated().map { index, set in
                    .init(
                        id: index,
                        exercise: set.exercise,
                        name: set.name,
                        detail: set.detail(locale: locale),
                        spoken: set.spoken(locale: locale),
                        at: CGPoint(x: set.at, y: set.level),
                    )
                },
            exercises: exercises.compactMap { exercise in
                beats[exercise.id].map {
                    .init(
                        id: exercise.id,
                        name: exercise.name,
                        detail: $0.detail(locale: locale),
                        spoken: $0.spoken(locale: locale),
                        stretches: $0.stretches,
                    )
                }
            },
            spoken: line.spoken(locale: locale),
        )
    }
}

extension CGPoint {
    fileprivate init(_ point: HeartRateLine.Point) {
        self.init(x: point.at, y: point.level)
    }
}

extension PlanStanding {
    init(_ against: AgainstPlan) {
        self = switch against {
        case .same: .same
        case .more: .more
        case .less: .less
        }
    }
}
