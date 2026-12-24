import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// What the heart rate button brings up: the workout's heart rate from its start to now,
/// moving with the time from the first second, with its low, average, and high
/// (`LiveHeartRateChart`); or, with none coming, why, and what to do (`HeartRateNotice`).
///
/// A finger on the chart picks the nearest set, which stays named a moment after the finger lifts
/// (`namedFor`), or until the next log.
struct HeartRateCard: View {
    let session: AppSession
    /// The workout as drawn, which the bar still holds as it ends.
    let live: LiveWorkout
    /// VoiceOver's escape.
    let escape: () -> Void

    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @State private var kept = KeptDrawing()
    /// The set picked, and how many were logged then.
    @State private var picked: (mark: HeartRateTrace.Mark, sets: Int)?
    @State private var isTouched = false
    @AccessibilityFocusState private var isFocused: Bool

    /// How long a set stays named once the finger lifts.
    private static let namedFor: Duration = .seconds(2)

    var body: some View {
        FittingLayout {
            ScrollView {
                // On the workout's own seconds, so the dot moves with the time in the bar.
                TimelineView(.periodic(from: live.workoutSession.clockStart, by: 1)) { context in
                    content(drawing(at: max(context.date, .now)))
                }
                .padding(Spacing.md)
            }
            // It scrolls only at a text size too large for the screen.
            .scrollBounceBehavior(.basedOnSize)
        }
        .clipShape(.rect(cornerRadius: Radius.card))
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.card))
        // Opened, or looked at again: Apple Health may have more by now.
        .task(id: scenePhase) {
            if scenePhase == .active {
                await session.fillHeartRates(at: .now)
            }
        }
        .task(id: isTouched) {
            guard !isTouched, picked != nil,
                  await (try? Task.sleep(for: Self.namedFor)) != nil else { return }
            picked = nil
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("workout.heartRateCard")
        .accessibilityFocused($isFocused)
        .accessibilityAction(.escape, escape)
        .onAppear { isFocused = true }
    }

    private func content(_ drawing: Drawing) -> some View {
        ZStack(alignment: .topLeading) {
            switch drawing.status {
            case .none, .looking, .live, .stopped:
                chart(drawing).transition(.opacity)
            case let .missing(isConnected):
                missing(isConnected: isConnected).transition(.opacity)
            case .notSetUp:
                HeartRateNotice(
                    "See your heart rate here",
                    detail: "It comes from your Watch, through Apple Health.",
                    key: "Continue",
                ) {
                    Task { await session.setUpHeartRate() }
                }
                .transition(.opacity)
            }
        }
        .animation(.fade, value: drawing.status.showsChart)
    }

    private func chart(_ drawing: Drawing) -> some View {
        let sets = live.workoutSession.sets.count
        return LiveHeartRateChart(
            drawing.trace,
            title: drawing.status.title,
            figures: drawing.figures,
            spokenFigures: drawing.spokenFigures,
            picked: picked.flatMap { $0.sets == sets ? $0.mark : nil },
            onPick: { mark in picked = mark.map { ($0, sets) } },
            onTouch: { isTouched = $0 },
        )
    }

    @ViewBuilder
    private func missing(isConnected: Bool) -> some View {
        if isConnected {
            HeartRateNotice(
                "Your Watch sent no heart rate",
                detail: """
                Wear it snugly, and check that PlusPlus can read heart rate in Apple Health.
                """,
            )
        } else {
            HeartRateNotice(
                "Your Watch isn't in this workout",
                detail: "Put it on, unlock it, and open PlusPlus there.",
                key: "Try again",
            ) {
                session.lookForHeartRate()
            }
        }
    }

    /// The readings go as the workout ends (`AppSession.heartRates`), so the last drawing holds
    /// while the card goes.
    private func drawing(at now: Date) -> Drawing {
        if session.workoutSession?.id == live.workoutSession.id,
           let status = session.shownHeartRateSignals?.status(at: now)
        {
            kept.drawing = Drawing(
                status,
                of: live.heartRate(
                    with: readings(at: now),
                    isFresh: status.isLive,
                    exercises: live.workoutSession.loggedExercises(in: session.exercises),
                    at: now,
                    locale: locale,
                ),
                at: now,
                locale: locale,
            )
        }
        return kept.drawing ?? Drawing(
            .none,
            of: live.heartRate(with: [], isFresh: false, exercises: [], at: now),
            at: now,
            locale: locale,
        )
    }

    private func readings(at now: Date) -> [HeartRate] {
        #if DEBUG
        if LaunchOptions.seedsHeartRate {
            var ended = live.workoutSession
            ended.endedAt = now
            return LaunchOptions.heartRates(of: ended)
        }
        #endif
        return session.heartRates
    }
}

/// The drawing last made, read, not observed, so keeping it redraws nothing.
private final class KeptDrawing {
    var drawing: Drawing?
}

/// What the card's chart shows at a moment.
private struct Drawing {
    let status: HeartRateStatus
    let trace: LiveHeartRateTrace
    let figures: [String]
    let spokenFigures: String

    init(_ status: HeartRateStatus, of line: LiveHeartRate, at now: Date, locale: Locale) {
        self.status = status
        if case let .stopped(reading) = status {
            figures = [reading.agoText(at: now, locale: locale)]
            spokenFigures = figures[0]
        } else {
            figures = line.summary?.figures(locale: locale) ?? []
            spokenFigures = line.summary?.spoken(locale: locale) ?? ""
        }
        let rate: Int? = switch status {
        case let .live(reading): reading.beats
        case .looking: HeartRateLabel.lookingPace
        case .none, .stopped, .missing, .notSetUp: nil
        }
        trace = LiveHeartRateTrace(
            runs: line.runs.map { $0.map(CGPoint.init) },
            gaps: line.gaps.map { .init(from: CGPoint($0.from), to: $0.to) },
            now: line.now,
            range: line.range,
            lines: line.lines
                .map { .init($0.formatted(.number.locale(locale)), beats: Double($0)) },
            marks: line.sets.enumerated().map { index, set in
                .init(
                    id: index,
                    exercise: set.exercise,
                    name: set.name,
                    detail: set.detail(locale: locale),
                    spoken: set.spoken(locale: locale),
                    at: CGPoint(x: set.at, y: set.lineBeats),
                )
            },
            // With no line yet, the dot alone, red, as one may still come.
            isLive: status.isLive || line.runs.isEmpty,
            rate: rate,
        )
    }
}

extension CGPoint {
    fileprivate init(_ point: HeartRateLine.Point) {
        self.init(x: point.at, y: point.beats)
    }
}

extension AppSession {
    /// `heartRateSignals`, with `-heartRate` in place of the Watch's in a debug build.
    var shownHeartRateSignals: HeartRateSignals? {
        var signals = heartRateSignals
        #if DEBUG
        if let reading = LaunchOptions.heartRate {
            signals?.reading = reading
        }
        #endif
        return signals
    }
}

extension HeartRateStatus {
    /// How the bar's button shows it; nil for no button.
    func face(locale: Locale) -> HeartRateFace? {
        switch self {
        case .none: nil
        case .looking: .looking
        case let .live(reading):
            .reading(reading.beats.formatted(.number.locale(locale)), rate: reading.beats)
        case .stopped: .stopped
        case .missing: .missing
        case .notSetUp: .notSetUp
        }
    }

    /// How VoiceOver reads the button, after "Heart rate, ".
    func spoken(at now: Date, locale: Locale) -> String {
        switch self {
        case .none: ""
        case .looking: "connecting"
        case let .live(reading):
            "\(reading.beats.formatted(.number.locale(locale))) beats per minute"
        case let .stopped(reading):
            switch reading.minutes(at: now) {
            case 0: "no reading for under a minute"
            case 1: "no reading for 1 minute"
            case let minutes:
                "no reading for \(minutes.formatted(.number.locale(locale))) minutes"
            }
        case .missing: "not available"
        case .notSetUp: "set up"
        }
    }

    fileprivate var title: String {
        switch self {
        case .looking(isConnected: false): "Connecting to your Watch"
        case .looking(isConnected: true): "Waiting for your heart rate"
        case .none, .live, .stopped, .missing, .notSetUp: "Heart rate"
        }
    }

    fileprivate var isLive: Bool {
        if case .live = self {
            return true
        }
        return false
    }

    fileprivate var showsChart: Bool {
        switch self {
        case .none, .looking, .live, .stopped: true
        case .missing, .notSetUp: false
        }
    }
}

extension HeartRate {
    /// "last reading 2 min ago", or "last reading 40s ago" under a minute.
    fileprivate func agoText(at now: Date, locale: Locale) -> String {
        let minutes = minutes(at: now)
        let seconds = max(Int(now.timeIntervalSince(at)), 0)
        return minutes == 0
            ? "last reading \(seconds.formatted(.number.locale(locale)))s ago"
            : "last reading \(minutes.formatted(.number.locale(locale))) min ago"
    }
}

/// The heart rate button's card, over the screen just under the bar while it is open. A touch
/// anywhere outside it closes it as it comes down, and still does its own work: a tap on a key
/// logs its set, a drag scrolls the list. One that comes down on the card leaves it, wherever it
/// goes, and so does all that happens by itself: a rest's end, a set logged on the Watch, the list
/// moving on. The button closes it on its own tap, and it goes with the button. VoiceOver, which
/// activates without a touch, closes it from what it activates (`WorkoutScreen.closeHeartRate()`),
/// and by its escape, which goes back to the button.
///
/// It grows out of the button's corner as it fades in, and goes the same way; with Reduce Motion it
/// fades. It is as tall as what it says, and no taller than the room above the keys, which it
/// then scrolls in. Not a system popover, which takes the first tap anywhere to close itself.
///
/// A view of its own, so a reading draws it again and not the whole workout screen.
struct HeartRateCardHost: View {
    let session: AppSession
    let live: LiveWorkout?
    /// The card's, and the button's.
    let touches: TouchRegions
    /// VoiceOver's escape.
    let escape: () -> Void
    @Binding var isOpen: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How small it starts, out of the button's corner.
    private static let grownFrom = 0.9

    var body: some View {
        // The same at any time: only what can change a status by itself does with it.
        let hasButton = session.shownHeartRateSignals.map { $0.status(at: .now) != .none } ?? false
        let isShown = isOpen && hasButton
        ZStack(alignment: .top) {
            if isShown, let live {
                HeartRateCard(session: session, live: live, escape: escape)
                    .onTouchDownOutside(touches) { isOpen = false }
                    .transition(
                        reduceMotion ? .opacity
                            : .scale(scale: Self.grownFrom, anchor: .topLeading)
                            .combined(with: .opacity),
                    )
            }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.xs)
        .animation(reduceMotion ? .fade : .tapChange, value: isShown)
        // The button gone, the card stays closed when it comes back.
        .onChange(of: hasButton) {
            if !hasButton {
                isOpen = false
            }
        }
    }
}

/// As tall as its one view's content, or as the room offered where that is less.
private struct FittingLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let whole = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(
            width: proposal.width ?? whole.width,
            height: min(whole.height, proposal.height ?? .infinity),
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

extension WorkoutScreen {
    var isHeartRateOpen: Binding<Bool> {
        let running = session.workoutSession?.id
        return Binding { running != nil && heartRateOpenIn == running } set: {
            heartRateOpenIn = $0 ? running : nil
        }
    }

    var heartRateCard: some View {
        HeartRateCardHost(
            session: session,
            // The workout the bar draws, as it ends too.
            live: (session.workoutSession ?? phase.endingWorkoutSession)
                .map { LiveWorkout(workout: workout, workoutSession: $0) },
            touches: heartRateTouches,
            escape: {
                closeHeartRate()
                heartRateEscapes += 1
            },
            isOpen: isHeartRateOpen,
        )
    }

    /// Closes the heart rate's card, from an action VoiceOver can run without a touch.
    func closeHeartRate() {
        if heartRateOpenIn != nil {
            heartRateOpenIn = nil
        }
    }
}
