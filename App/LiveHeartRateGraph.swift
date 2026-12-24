import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// The heart rate of the workout in progress, from its start to its newest reading, under the bar
/// while the heart rate button has it open: the after-workout chart, low, a red dot at the newest
/// reading. A finger on it picks the nearest set, as there, which stays named a moment after the
/// finger lifts (`namedFor`), or until the next log. Until there are readings enough for a line it
/// is the heading alone, over two lines at round heart rates.
///
/// Its text stops growing where the bar's does, so it leaves the list its room.
struct LiveHeartRateGraph: View {
    let session: AppSession
    /// The workout as drawn, which the screen still holds as it ends.
    let live: LiveWorkout
    let isOpen: Bool

    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @State private var kept = KeptTrace()
    /// The set picked, and how many were logged then.
    @State private var picked: (mark: HeartRateTrace.Mark, sets: Int)?
    @State private var isTouched = false

    /// The line's height, low enough to leave a rest's count in view under it.
    private static let height: CGFloat = 60
    /// How long a set stays named once the finger lifts.
    private static let namedFor: Duration = .seconds(2)

    var body: some View {
        let sets = live.workoutSession.sets.count
        HeartRateChart(
            trace,
            picked: picked.flatMap { $0.sets == sets ? $0.mark : nil },
            height: Self.height,
            onPick: { mark in picked = mark.map { ($0, sets) } },
            onTouch: { isTouched = $0 },
        )
        .task(id: isTouched) {
            guard !isTouched, picked != nil,
                  await (try? Task.sleep(for: Self.namedFor)) != nil else { return }
            picked = nil
        }
        // Opened, or looked at again: Apple Health may have more by now.
        .task(id: isOpen && scenePhase == .active) {
            if isOpen, scenePhase == .active {
                await session.fillHeartRates(at: .now)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.xs)
        .hiddenBehindDrawer()
        .accessibilityIdentifier("workout.heartRateGraph")
    }

    /// The readings go as the workout ends (`AppSession.heartRates`), so the last trace holds
    /// while the ending plays.
    private var trace: HeartRateTrace {
        guard session.workoutSession?.id == live.workoutSession.id else {
            return kept.trace ?? .waiting
        }
        let trace = HeartRateTrace(
            live.soFar(with: readings),
            exercises: live.workoutSession.loggedExercises(in: session.exercises),
            planned: live.plannedSets,
            locale: locale,
        ) ?? .waiting
        kept.trace = trace
        return trace
    }

    private var readings: [HeartRate] {
        #if DEBUG
        if LaunchOptions.seedsHeartRate {
            var ended = live.workoutSession
            ended.endedAt = .now
            return LaunchOptions.heartRates(of: ended)
        }
        #endif
        return session.heartRates
    }
}

/// The trace last drawn, read, not observed, so keeping it redraws nothing.
private final class KeptTrace {
    var trace: HeartRateTrace?
}

extension HeartRateTrace {
    /// With no line yet.
    fileprivate static let waiting = Self(
        runs: [],
        lines: [.init("100", at: 0.25), .init("120", at: 0.75)],
        detail: "",
        marks: [],
        exercises: [],
        spoken: "Heart rate",
    )

    /// A workout's heart rate `soFar`, each set out of how many are `planned`; nil with too
    /// little of it to draw.
    fileprivate init?(
        _ soFar: FinishedWorkout,
        exercises: [LoggedExercise],
        planned: [Exercise.ID: Int],
        locale: Locale,
    ) {
        guard let line = soFar.heartRateLine else { return nil }
        let runs = line.runs.map { $0.map { CGPoint(x: $0.at, y: $0.level) } }
        self.init(
            runs: runs,
            lines: line.marks.map {
                .init($0.beats.formatted(.number.locale(locale)), at: $0.level)
            },
            detail: line.detail(locale: locale),
            marks: soFar.heartRateSets(of: exercises, on: line, planned: planned, locale: locale)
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
            exercises: [],
            spoken: line.spoken(locale: locale),
            newest: runs.last?.last,
        )
    }
}

/// Opening and closing the graph.
extension WorkoutScreen {
    /// The workout the bar draws, as it ends too.
    private var drawnLive: LiveWorkout? {
        (session.workoutSession ?? phase.endingWorkoutSession)
            .map { LiveWorkout(workout: workout, workoutSession: $0) }
    }

    /// Whether the graph shows: opened in this workout, until the bar lets the workout go.
    var showsHeartRateGraph: Bool {
        barShowsWorkout && drawnLive.map { session.graphOpenIn == $0.workoutSession.id } == true
    }

    /// The graph's room under the bar, which the list moves down by, the graph drawn over it
    /// (`heartRateGraph`). The bar's blur reaches as far as the text and shapes drawn in here,
    /// clipped or not: with the graph itself, it reached the graph's end at the first frame, and
    /// with nothing, or only a fill, not at all. So a character too faint to see rides on the
    /// room's bottom edge, and takes the blur along.
    var heartRateGraphRoom: some View {
        let isOpen = showsHeartRateGraph
        return Color.clear
            .frame(height: isOpen ? graphHeight : 0)
            .overlay(alignment: .bottom) {
                Text(verbatim: ".")
                    .foregroundStyle(Color.pp(.background))
                    .opacity(0.02)
                    .accessibilityHidden(true)
            }
            .animation(reduceMotion ? nil : .scroll, value: isOpen)
    }

    /// The graph, over its room.
    var heartRateGraph: some View {
        let isOpen = showsHeartRateGraph
        return OpeningRoom(isOpen: isOpen) {
            if let drawnLive {
                LiveHeartRateGraph(session: session, live: drawnLive, isOpen: isOpen)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { graphHeight = $0 }
            }
        }
        .animation(reduceMotion ? nil : .scroll, value: isOpen)
    }

    /// Opens or closes the graph, the list keeping its place under it. Only while the list is
    /// still: mid-move, at Start, while a row is held, or while the workout ends, a tap does
    /// nothing, as the list is on its way to a place of its own.
    func toggleHeartRateGraph() {
        let isResting = phase.resting?.beat == .settled
        guard session.workoutSession != nil, phase.isAtRest || isResting, !rowHold.isHeld,
              !isCrossfading, !opensOnCurrent || currentPlace == nil
        else { return }
        graphHold = max(scrollBeat.scrolledY, 0)
        withAnimation(reduceMotion ? nil : .scroll) {
            session.toggleHeartRateGraph()
        }
        graphTurns += 1
    }

    /// While the graph opens or closes, keeps the list scrolled as far as it was, so the row at
    /// the top edge stays at that edge as it moves, the current exercise's too: a scroll view
    /// keeps its content where it is on screen as the room above it changes.
    func keepUnderGraph(_ extent: ScrollExtent) {
        guard let graphHold, !isScrollingByHand, !isMovingOn, !isStarting else { return }
        let held = min(graphHold, extent.endY)
        guard abs(extent.scrolledY - held) > 0.1 else { return }
        withTransaction(\.disablesAnimations, true) {
            scrollPosition.scrollTo(y: held)
        }
    }

    /// Lets the list go once the graph has opened or closed.
    func letGraphHoldGo() async {
        guard graphHold != nil,
              await (try? Task.sleep(for: .seconds(2 * Motion.scroll))) != nil else { return }
        graphHold = nil
    }
}
