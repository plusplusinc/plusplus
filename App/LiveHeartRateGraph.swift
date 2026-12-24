import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// The heart rate of the workout in progress, from its start to its newest reading, under the bar
/// while the heart rate button has it open: the after-workout chart, low, a red dot at the newest
/// reading. A finger on the line picks the nearest set, as there, and lifting puts the heading
/// back at once. Until there are readings enough for a line it is the heading alone.
///
/// Its text stops growing where the bar's does, so it leaves the list its room.
struct LiveHeartRateGraph: View {
    let session: AppSession
    /// The workout as drawn, which the screen still holds as it ends.
    let live: LiveWorkout

    @Environment(\.locale) private var locale
    @State private var kept = KeptTrace()

    var body: some View {
        HeartRateChart(trace, shrink: 1)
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
        highest: "",
        lowest: nil,
        marks: [],
        exercises: [],
        spoken: "Heart rate",
        atRest: "",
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
        let highest = line.highest.formatted(.number.locale(locale))
        self.init(
            runs: runs,
            highest: highest,
            lowest: nil,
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
            atRest: "high \(highest) bpm",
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

    /// The graph's room, under the bar and above the list.
    var heartRateGraph: some View {
        let isOpen = showsHeartRateGraph
        return OpeningRoom(isOpen: isOpen) {
            if let drawnLive {
                LiveHeartRateGraph(session: session, live: drawnLive)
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
              !isCrossfading, !opensOnCurrent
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
