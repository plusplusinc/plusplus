import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A finished workout, in the two places it shows: on the workout screen itself from Finish until
/// Done, where each exercise has next time's numbers to set, and opened from Log, where each says
/// how it moved since the last time.
///
/// The list, the chart over it, and how they move are `FinishedList`'s. One exercise is open at a
/// time: its sets as purple bars, each opening a sheet to put it right (`FinishedSetSheet`), and
/// after Finish, "Next time" over the numbers it will ask for, large, set by the chevrons beside
/// them or, exactly and by set, in the sheet a tap on one opens (`NextTimeSheet`).
///
/// The heart rate is the Watch's own right after Finish, else what Apple Health has of it, or in
/// Log a line that offers to ask.
struct FinishedView: View {
    /// Where it shows.
    enum Place: Equatable {
        /// `from` is where the workout's first row was, from the bar down.
        case afterFinish(from: CGFloat?)
        case log
    }

    enum Opened: Identifiable {
        /// A set, by its place among those done of the exercise.
        case set(FinishedItem.ID, Int)
        case next(WorkoutExercise.ID, PlanPart)

        var id: String {
            switch self {
            case let .set(item, index): "\(item.row) \(item.exercise) \(index)"
            case let .next(row, part): "\(row) \(part.rawValue)"
            }
        }
    }

    let session: AppSession
    let id: WorkoutSession.ID
    let place: Place
    /// The workout last finished (`AppSession.finished`), handed over rather than read here: this
    /// view sometimes missed a change that came within its first frames, as heart rate from the
    /// Watch can, though the screen around it was told.
    let finished: FinishedWorkout?
    @Binding var isTitleUnderBar: Bool
    /// Raised to scroll it to its title.
    var toTop = 0

    @State var opened: Opened?
    /// What Apple Health has, gone with this; nil until it is known, which in Log it nearly always
    /// is from the first frame (`AppSession.openLogged(_:)`).
    @State private var fromHealth: HealthHeartRate?
    /// Whether the chart's room is there whatever comes, so nothing moves once Log has opened this
    /// without knowing.
    @State private var holdsChart: Bool
    @State private var wasAway = false
    /// The exercise whose time a finger on the chart is at, which its band and its purple go to.
    @State private var touched: FinishedItem.ID?
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var isNameFocused: Bool
    @Environment(\.locale) var locale
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        session: AppSession,
        id: WorkoutSession.ID,
        place: Place,
        finished: FinishedWorkout?,
        isTitleUnderBar: Binding<Bool>,
        toTop: Int = 0,
    ) {
        self.session = session
        self.id = id
        self.place = place
        self.finished = finished
        _isTitleUnderBar = isTitleUnderBar
        self.toTop = toTop
        let known = place == .log ? session.loggedHeartRate(of: id) : nil
        _fromHealth = State(initialValue: known)
        _holdsChart = State(initialValue: place == .log && known == nil)
    }

    /// How long the workout is seen finished before Apple's sheet may cover it.
    private static let seenFor: Duration = .seconds(1)

    /// Whether Apple's sheet may come up over it: not over one of its own.
    private var mayAsk: Bool {
        place != .log && scenePhase == .active && session.showsFinishWithWatch && opened == nil
    }

    var body: some View {
        // Kept by the session through the trip to Log, so what shows never blanks as it goes.
        if let workoutSession = session.finishedWorkoutSession(id) {
            list(workoutSession)
                // Again on coming back to the app, as from allowing it in the Health app.
                .task(id: scenePhase == .active) {
                    guard scenePhase == .active else { return wasAway = true }
                    if fromHealth == nil || wasAway {
                        await readHealth(workoutSession)
                    }
                }
                .task(id: mayAsk) {
                    guard mayAsk, await (try? Task.sleep(for: Self.seenFor)) != nil
                    else { return }
                    await session.askToAttachHeartRate()
                }
        }
    }

    private func readHealth(_ workoutSession: WorkoutSession) async {
        let read = await session.healthHeartRate(of: workoutSession)
        guard !Task.isCancelled else { return }
        let isFading = reduceMotion || holdsChart
        withAnimation(isFading ? .fade : .tapChange) { fromHealth = read }
    }

    /// The Watch's readings right after its finish; until they come, or where none do, the more of
    /// what the phone had heard and what Apple Health has.
    private func readings(of workoutSession: WorkoutSession) -> HeartRateReadings? {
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

    private func list(_ workoutSession: WorkoutSession) -> some View {
        // Right after Finish the workout's own rows, in its order; in Log, what was done, from the
        // workout as it is now, if it still is.
        let finished = place == .log ? nil : finished
        let workout = finished?.workout
            ?? session.listed.first { $0.id == workoutSession.workoutID }
        let items = finished?.items(in: session.exercises)
            ?? workoutSession.items(in: session.exercises, of: workout)
        let readings = readings(of: workoutSession)
        let heartRate = readings.flatMap {
            FinishedHeartRate($0, items: items, workout: workout, locale: locale)
        }
        let changes = place == .log ? changes(in: workoutSession) : [:]
        return FinishedList(
            items,
            links: Set(items.filter(\.joinsNext).map(\.id)),
            undone: Set(items.filter { $0.logged == nil }.map(\.id)),
            hasChart: heartRate != nil || holdsChart,
            from: from,
            moves: !reduceMotion,
            toTop: toTop,
        ) {
            title(workoutSession, offersHeartRate: readings == nil && fromHealth == .offers)
        } chart: { opened, open in
            if heartRate != nil || holdsChart {
                FinishedChart(
                    heartRate?.trace,
                    beats: heartRate?.beats,
                    sets: heartRate?.sets ?? [],
                    part: (touched ?? opened.id).flatMap { heartRate?.part(of: $0) },
                    zoom: heartRate?.zoom(to: opened.id, opens: opened.count) ?? .none,
                    note: heartRate == nil && fromHealth != nil ? "No heart rate recorded" : nil,
                    follow: { place in
                        let item = place.flatMap { heartRate?.item(at: $0) }
                        if item != touched {
                            touched = item
                        }
                    },
                    pick: { place in
                        heartRate?.item(at: place).map(open)
                        touched = nil
                    },
                )
                .padding(.horizontal, Spacing.md)
                .padding(.vertical, Spacing.sm)
            }
        } row: { item, state in
            row(item, state, finished, changes[item.id.exercise], heartRate)
        }
        .sheet(item: $opened) { sheet($0, of: items) }
        .onAppear {
            guard place != .log else { return }
            isNameFocused = true
            #if DEBUG
            if LaunchOptions.seedsHeartRate {
                session.take(LaunchOptions.heartRates(of: workoutSession), of: id)
            }
            #endif
        }
    }

    private var from: CGFloat? {
        if case let .afterFinish(from) = place { from } else { nil }
    }

    private func changes(in workoutSession: WorkoutSession) -> [Exercise.ID: Change] {
        let exercises = session.log?.exercises(of: workoutSession, in: session.exercises) ?? []
        return Dictionary(exercises.map { ($0.exercise.id, $0.change) }) { first, _ in first }
    }

    /// The workout's name as its own screen has it, with how long it took where that has how long
    /// it takes, and under it, where that has when it is next, when it was.
    private func title(
        _ workoutSession: WorkoutSession,
        offersHeartRate: Bool,
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            NameAndLength(length: workoutSession.minutesText(locale: locale)) {
                Text(LogScreen.name(of: workoutSession))
                    .ppScreenTitleFont()
                    .foregroundStyle(.pp(.textPrimary))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .marksTitle(underBar: $isTitleUnderBar)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($isNameFocused)
                    .accessibilityIdentifier("finished.title")
            }
            FinishedDay(
                day: place == .log ? workoutSession.dayText(locale: locale) : "Today",
                spoken: workoutSession.spokenDay(locale: locale),
            )
            // In Log alone: right after Finish there are other things to do.
            if place == .log, offersHeartRate {
                QuietOffer("Show heart rate from Apple Health", symbol: "heart") {
                    Task {
                        await session.askForHeartRate()
                        await readHealth(workoutSession)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.md)
        .padding(.top, RailRowMetrics.verticalInset)
        .padding(.bottom, Spacing.md)
    }
}
