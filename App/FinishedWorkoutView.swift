import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A finished workout, the same page in both the places it shows: right after Finish
/// (`FinishedScreen`), where what differed from the plan can change next time's, and opened from
/// Log, where the plan is only told.
///
/// From the top: its name and when it was; in large figures its average heart rate, where there is
/// any, its length, and its sets; and each exercise once, in the order first done, with what was
/// done in purple and at most one note trailing. Right after Finish the note is how it went against
/// its plan, or once next time asks for something else, that; in Log it is how it moved since the
/// last time.
///
/// The heart rate is the Watch's own right after Finish, else what Apple Health has of it, or in
/// Log a line that offers to ask. It runs down the list's leading side (`HeartRateList`), and a tap
/// on its average opens the chart of it under the figures (`HeartRateChart`). A workout of one
/// exercise has no line, and its chart is open from the start.
///
/// A tap on an exercise opens it in place, one at a time, on its sets to put right and, after
/// Finish, next time's numbers (`OpenedExercise`). After Finish, an exercise with no set done is
/// named at the end; Log can't know of one.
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

    @State private var open: Exercise.ID?
    /// What Apple Health has, read as the page shows and gone with it.
    @State private var fromHealth = HealthHeartRate.nothing
    /// Whether that is known, or has been waited for long enough (`longestWait`): until then what
    /// the heart rate makes room for isn't shown, so nothing moves as it comes.
    @State private var isReady = false
    /// Whether the heart rate's chart is open; nil until it is tapped.
    @State private var isChartOpen: Bool?
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var isNameFocused: Bool
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Longer than Apple Health takes to answer, but where it is stuck.
    private static let longestWait: Duration = .seconds(1)

    /// Right after Finish there is no way back, so nothing for a bar to hold.
    private var hasBar: Bool {
        place == .log
    }

    /// The room of the bar that isn't there, which keeps the name where it is with one.
    private static let barHeight: CGFloat = 54

    var body: some View {
        // Kept by the session through the trip to Log, so what shows never blanks as it goes.
        if let workoutSession = session.finishedWorkoutSession(id) {
            content(workoutSession)
                // Again on coming back to the app, as from allowing it in the Health app.
                .task(id: scenePhase == .active) {
                    guard scenePhase == .active else { return }
                    await readHealth(workoutSession)
                }
                .task {
                    guard await (try? Task.sleep(for: Self.longestWait)) != nil else { return }
                    show { }
                }
        }
    }

    private func readHealth(_ workoutSession: WorkoutSession) async {
        let read = await session.healthHeartRate(of: workoutSession)
        guard !Task.isCancelled else { return }
        show { fromHealth = read }
    }

    /// Makes `change`, to what the heart rate is, and shows the page: all of it together at first,
    /// and one that comes later opens its room.
    private func show(_ change: () -> Void) {
        guard isReady else {
            change()
            withAnimation(.fade) { isReady = true }
            return
        }
        withAnimation(reduceMotion ? nil : .unfold, change)
    }

    /// The Watch's readings right after its finish; until they come, or where none do, the more of
    /// what the phone had heard and what Apple Health has.
    private func heartRate(of workoutSession: WorkoutSession) -> HeartRateReadings? {
        // Only kept in memory, until the next finish.
        let finished = finished?.workoutSession.id == workoutSession.id ? finished : nil
        if let finished, !finished.heartRates.isEmpty {
            return HeartRateReadings(finished.heartRates, of: workoutSession)
        }
        let heard = HeartRateReadings(finished?.heardHeartRates ?? [], of: workoutSession)
        guard case let .readings(readings) = fromHealth else {
            return heard.readings.isEmpty ? nil : heard
        }
        let read = HeartRateReadings(readings, of: workoutSession)
        return heard.readings.count > read.readings.count ? heard : read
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
        let logged = workoutSession.loggedExercises(in: session.exercises)
        let readings = heartRate(of: workoutSession)
        let heartRate = readings.flatMap {
            FinishedHeartRate($0, exercises: logged, locale: locale)
        }
        let isShown = hasArrived && isReady
        return ExerciseScroll(open: $open) {
            FoldStack {
                title(workoutSession)
                figures(workoutSession, heartRate, isChartOpen: isChartOpen ?? (logged.count == 1))
                    .padding(.top, Spacing.lg)
                    .opacity(isShown ? 1 : 0)
                if place == .log, readings == nil, fromHealth == .offers {
                    offer(workoutSession)
                        .padding(.top, Spacing.lg)
                        .opacity(isShown ? 1 : 0)
                }
            }
            // Where the workout's own title sits.
            .padding(.top, RailRowMetrics.verticalInset + (hasBar ? 0 : Self.barHeight))
            .padding(.bottom, Spacing.sm)
        } rows: {
            exercises(logged, of: workoutSession, heartRate)
                .padding(.bottom, Spacing.lg)
                .opacity(isShown ? 1 : 0)
        }
        // The Watch's own coming in place of what the phone had heard.
        .animation(reduceMotion ? nil : .unfold, value: finished?.heartRates.count)
        .background { Color.pp(.background).ignoresSafeArea() }
        // Named for the back button's menu, its place in the bar empty: the name is the page's.
        .navigationTitle(LogScreen.name(of: workoutSession))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbarVisibility(hasBar ? .automatic : .hidden, for: .navigationBar)
        .onAppear {
            if place == .afterFinish, !hasArrived {
                isNameFocused = true
            }
        }
    }

    private func exercises(
        _ logged: [LoggedExercise],
        of workoutSession: WorkoutSession,
        _ heartRate: FinishedHeartRate?,
    ) -> some View {
        let changes = session.log.map { log in
            Dictionary(
                log.exercises(of: workoutSession, in: session.exercises)
                    .map { ($0.exercise.id, $0.change) },
            ) { first, _ in first }
        } ?? [:]
        return HeartRateList(heartRate?.side) {
            ForEach(logged) { exercise in
                row(exercise, change: changes[exercise.id], heartRate?.levels[exercise.id])
            }
            if place == .afterFinish, let notDone = finished?.notDoneText(locale: locale) {
                Text(notDone)
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
                    .padding(.top, Spacing.md)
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

    /// The large figures, and under them the chart, open or not.
    private func figures(
        _ workoutSession: WorkoutSession,
        _ heartRate: FinishedHeartRate?,
        isChartOpen: Bool,
    ) -> some View {
        let length = workoutSession.lengthFigure(locale: locale)
        let sets = workoutSession.setsDone
        let average = heartRate?.average.formatted(.number.locale(locale))
        return FoldStack {
            WorkoutFigures(
                heartRate: average.map { average in
                    .init(
                        .init(average, "avg bpm"),
                        spoken: "Average heart rate \(average) beats per minute",
                        isOpen: isChartOpen,
                    ) {
                        withAnimation(reduceMotion ? nil : .unfold) {
                            self.isChartOpen = !isChartOpen
                        }
                    }
                },
                length: .init(length.number, length.unit),
                sets: .init(
                    sets.formatted(.number.locale(locale)),
                    sets == 1 ? "set" : "sets",
                ),
                spoken: workoutSession.spokenFigures(locale: locale),
            )
            Fold(isOpen: isChartOpen && heartRate != nil) {
                if let heartRate {
                    HeartRateChart(heartRate.chart)
                        .padding(.top, Spacing.lg)
                }
            }
        }
    }

    private func row(
        _ exercise: LoggedExercise,
        change: Change?,
        _ heartRate: HeartRateLevels.Exercise?,
    ) -> some View {
        let isOpen = open == exercise.id
        let finished = place == .afterFinish ? finished : nil
        let next = finished?.nextText(of: exercise.id, locale: locale)
        let standing = finished.map { $0.planNote(of: exercise, locale: locale) }
            ?? change?.note(locale: locale)
        let plannedSets = finished?.setsPlanned(of: exercise)
        let spoken = [
            // Open, its sets say how they went.
            exercise.spoken(
                change: change,
                showsPlan: !isOpen,
                plannedSets: plannedSets,
                locale: locale,
            ),
            isOpen ? nil : next.map { "Next time \($0.spoken)" },
            heartRate?.spoken(locale: locale),
        ]
        .compactMap(\.self)
        .joined(separator: ". ")
        return ExerciseRow(
            exercise.id,
            name: exercise.name,
            figures: exercise.doneText(locale: locale),
            note: next.map { .quiet("Next time \($0.text)") }
                ?? standing.flatMap { ExerciseNote($0, in: place) },
            spoken: spoken,
            isOpen: isOpen,
        ) {
            OpenedExercise(
                session: session,
                id: id,
                place: place,
                exercise: exercise,
                finished: finished,
                review: exercise.reviewText(
                    change: change,
                    plannedSets: plannedSets,
                    locale: locale,
                ),
                heartRate: heartRate,
            )
        }
    }
}

extension ExerciseNote {
    /// Less than the plan asked for is yellow; less than last time, which nobody asked for, gray.
    fileprivate init?(_ note: StandingNote, in place: FinishedWorkoutView.Place) {
        switch note.against {
        case .same: return nil
        case .more: self = .more(note.text)
        case .less: self = place == .log ? .quiet(note.text) : .less(note.text)
        }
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
