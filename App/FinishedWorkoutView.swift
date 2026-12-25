import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A finished workout, the same page in both the places it shows: right after Finish
/// (`FinishedScreen`), where what differed from the plan can change next time's, and opened from
/// Log, where the plan is only told.
///
/// From the top: its name and when it was; its length and its sets in large figures; its heart
/// rate, where there is any, which stays at the bar as the rest scrolls; and each exercise once, in
/// the order first done, with what was done in purple and at most one note trailing. Right after
/// Finish the note is how it went against its plan, or once next time asks for something else,
/// that; in Log it is how it moved since the last time.
///
/// The heart rate is the Watch's own right after Finish, else what Apple Health has of it, or in
/// Log a line that offers to ask.
///
/// Exercises done as a superset sit together under that label. A tap on one opens its sheet
/// (`FinishedExerciseSheet`), its sets to put right and, after Finish, next time's numbers. After
/// Finish, an exercise with no set done is named at the end; Log can't know of one.
struct FinishedWorkoutView: View {
    /// Where it shows.
    enum Place {
        case afterFinish
        case log
    }

    struct OpenedExercise: Identifiable {
        let id: Exercise.ID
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
    /// Told as an exercise's sheet comes up and goes.
    var onExerciseOpen: (Bool) -> Void = { _ in }

    @State var opened: OpenedExercise?
    @State private var isTitleUnderBar = false
    /// What Apple Health has, read as the page shows and gone with it.
    @State private var fromHealth = HealthHeartRate.nothing
    /// Whether that is known, or has been waited for long enough (`longestWait`): until then what
    /// the heart rate makes room for isn't shown, so nothing moves as it comes.
    @State private var isReady = false
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var isNameFocused: Bool
    @Environment(\.locale) var locale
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
        withAnimation(reduceMotion ? nil : .tapChange, change)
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
            FinishedHeartRate(
                $0,
                exercises: logged,
                workout: workout(of: workoutSession),
                locale: locale,
            )
        }
        let isShown = hasArrived && isReady
        return ExerciseScroll(heartRate?.chart, isChartShown: isShown) {
            title(workoutSession)
                // Where the workout's own title sits.
                .padding(.top, RailRowMetrics.verticalInset + (hasBar ? 0 : Self.barHeight))
                .padding(.bottom, Spacing.lg)
                .marksTitle(underBar: $isTitleUnderBar)
            figures(workoutSession)
                .padding(.bottom, Spacing.md)
                .opacity(isShown ? 1 : 0)
            if place == .log, readings == nil, fromHealth == .offers {
                offer(workoutSession)
                    .padding(.top, Spacing.sm)
                    .padding(.bottom, Spacing.md)
                    .opacity(isShown ? 1 : 0)
            }
        } rows: {
            exercises(logged, of: workoutSession, heartRate)
                // As far under what is over it as that is under what is over it: the chart has
                // its own room.
                .padding(.top, heartRate == nil ? Spacing.sm : 0)
                .padding(.bottom, Spacing.lg)
                .opacity(isShown ? 1 : 0)
        }
        // The Watch's own coming in place of what the phone had heard.
        .animation(reduceMotion ? nil : .tapChange, value: finished?.heartRates.count)
        .background { Color.pp(.background).ignoresSafeArea() }
        .navigationTitle(LogScreen.name(of: workoutSession))
        .navigationBarTitleDisplayMode(.inline)
        // The name in the bar only once the page's own is under it.
        .toolbar {
            ToolbarItem(placement: .principal) { barTitle(workoutSession) }
        }
        .toolbarVisibility(hasBar ? .automatic : .hidden, for: .navigationBar)
        .onAppear {
            if place == .afterFinish, !hasArrived {
                isNameFocused = true
            }
        }
        .onChange(of: opened != nil) { onExerciseOpen($1) }
        .sheet(item: $opened) { opened in
            FinishedExerciseSheet(
                session: session,
                id: id,
                place: place,
                exercise: opened.id,
                finished: place == .afterFinish ? finished : nil,
                heartRate: heartRate?.beats[opened.id],
            )
        }
    }

    /// The workout it was done from: as at the finish, or in Log as it is now, if it still is.
    func workout(of workoutSession: WorkoutSession) -> Workout? {
        place == .afterFinish ? finished?.workout
            : session.listed.first { $0.id == workoutSession.workoutID }
    }

    private func barTitle(_ workoutSession: WorkoutSession) -> some View {
        Text(LogScreen.name(of: workoutSession))
            .font(.ppBarTitle)
            .lineLimit(1)
            .opacity(isTitleUnderBar ? 1 : 0)
            .accessibilityHidden(!isTitleUnderBar)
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

    private func figures(_ workoutSession: WorkoutSession) -> some View {
        let length = workoutSession.lengthFigure(locale: locale)
        let sets = workoutSession.setsDone
        return WorkoutFigures(
            length: .init(length.number, length.unit),
            sets: .init(
                sets.formatted(.number.locale(locale)),
                sets == 1 ? "set" : "sets",
            ),
            spoken: workoutSession.spokenFigures(locale: locale),
        )
    }
}
