import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// The heart rate of the workout in progress, from its start to its newest reading, in the heart
/// rate button's popover: the after-workout chart, low, a red dot at the newest reading. A finger
/// on it picks the nearest set, as there, which stays named a moment after the finger lifts
/// (`namedFor`), or until the next log. Until there are readings enough for a line it is the
/// heading alone, over two lines at round heart rates.
struct LiveHeartRateGraph: View {
    let session: AppSession
    /// The workout as drawn, which the bar still holds as it ends.
    let live: LiveWorkout

    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @State private var kept = KeptTrace()
    /// The set picked, and how many were logged then.
    @State private var picked: (mark: HeartRateTrace.Mark, sets: Int)?
    @State private var isTouched = false

    /// The line's height, low enough to leave a rest's count in view under the popover.
    private static let height: CGFloat = 60
    /// How wide it is, where the screen has the room.
    private static let width: CGFloat = 370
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
        .task(id: scenePhase) {
            if scenePhase == .active {
                await session.fillHeartRates(at: .now)
            }
        }
        .padding(Spacing.md)
        .frame(idealWidth: Self.width, maxWidth: Self.width)
        .accessibilityIdentifier("workout.heartRateGraph")
    }

    /// The readings go as the workout ends (`AppSession.heartRates`), so the last trace holds
    /// while the popover goes.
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
            detail: "",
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
            spoken: "Heart rate so far",
            newest: runs.last?.last,
        )
    }
}

/// The graph's popover.
extension WorkoutScreen {
    var isHeartRateOpen: Binding<Bool> {
        let running = session.workoutSession?.id
        return Binding { running != nil && heartRateOpenIn == running } set: {
            heartRateOpenIn = $0 ? running : nil
        }
    }

    /// What the popover points at: nothing to see, under the heart rate button at the bar's
    /// bottom edge. From the button itself, iOS 27 grew it out of the button's glass and over the
    /// button. While it shows, the system takes a tap anywhere outside it, the button and the
    /// keys too, to close it, and nothing else.
    var heartRatePopover: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .popover(isPresented: isHeartRateOpen, arrowEdge: .top) {
                if let live = drawnLive {
                    LiveHeartRateGraph(session: session, live: live)
                        .presentationCompactAdaptation(.popover)
                }
            }
            .accessibilityHidden(true)
            .padding(.leading, Self.arrowInset)
    }

    /// How far in the arrow is: under the button, right of its middle, as nearer the popover's
    /// corner than this the arrow squared the corner off.
    private static let arrowInset: CGFloat = 78

    /// The workout the bar draws, as it ends too.
    private var drawnLive: LiveWorkout? {
        (session.workoutSession ?? phase.endingWorkoutSession)
            .map { LiveWorkout(workout: workout, workoutSession: $0) }
    }
}
