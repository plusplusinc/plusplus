import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// What a workout screen's dialog asks about ending its workout.
enum EndQuestion: Equatable {
    /// End was tapped, beside Continue or Finish workout on a paused workout: how to end it,
    /// finished or discarded (`EndAsk`).
    case end
    /// Nothing has been logged for two hours: whether it is done (`WorkoutScreen.askIfDone()`).
    case leftOpen(LeftOpen)

    var isLeftOpen: Bool {
        self != .end
    }
}

/// What End's dialog asks and chooses between, a workout screen's own finish and discard; and
/// `keepGoing`, run whenever the dialog goes, which does nothing once either has ended the
/// workout. Held by the screen, or, for a workout pushed on the Workouts screen, by that one
/// (`WorkoutScreen.endChoices`).
struct EndChoices {
    let question: EndQuestion
    let finish: () -> Void
    let discard: () -> Void
    let keepGoing: () -> Void
}

extension View {
    /// Asks whether to finish the workout and keep it, or discard it, while `choices` holds the
    /// screen's; the scratch app's dialog. iOS draws it as a popover whose arrow points at the
    /// view it is attached to. Attached to the whole screen, navigation stack included, it sits
    /// at the bottom, in the same place wherever the workout was opened from.
    func endWorkoutDialog(
        choosing choices: Binding<EndChoices?>,
        session: AppSession,
    ) -> some View {
        modifier(EndWorkoutDialog(choices: choices, session: session))
    }
}

/// End's dialog, a modifier with a body of its own: the dialog's buttons are built as that body
/// runs, open or not, and they read the workout session, which each set logged changes. Read in
/// the screen's body, every set drew that whole screen again, the list a workout covers included.
///
/// Of a workout left open, it asks whether it is done, with End's own words for the answers:
/// Finish workout, or, with nothing logged to keep, Discard workout, as End offers then.
private struct EndWorkoutDialog: ViewModifier {
    @Binding var choices: EndChoices?
    let session: AppSession
    @Environment(\.locale) private var locale

    func body(content: Content) -> some View {
        let asked = choices
        let offersFinish = session.workoutSession?.offersFinish == true
        let isLeftOpen = asked?.question.isLeftOpen == true
        content.confirmationDialog(
            isLeftOpen ? "Are you done with this workout?" : "End this workout?",
            // Set to false however the dialog goes, the only word of a tap outside it, and after
            // a button's action has run (Apple's documentation), so a Finish has already ended
            // the workout. Taken back by the screen, `choices` is nil by then: nothing answered.
            isPresented: Binding { choices != nil } set: { isPresented in
                // Kept going with before the question goes: the screen can draw between the two,
                // and with the question gone first, a workout still left open was asked about
                // again at once.
                if !isPresented {
                    choices?.keepGoing()
                    choices = nil
                }
            },
            titleVisibility: .visible,
        ) {
            // Only with something to keep: until a set is done, it can only be discarded.
            if offersFinish {
                Button("Finish workout") { asked?.finish() }
            }
            if !isLeftOpen || !offersFinish {
                Button("Discard workout", role: .destructive) { asked?.discard() }
            }
            // iPhone leaves a cancel button out, a tap outside being the way back. Nobody tapped
            // End to bring this question up, so its other answer shows.
            Button("Keep going", role: isLeftOpen ? nil : .cancel) { }
        } message: {
            if case let .leftOpen(open) = asked?.question {
                let since = open.sinceText(at: .now, locale: locale)
                if offersFinish {
                    Text("""
                    Nothing has been logged since \(since). Finish ends the workout at your last \
                    set.
                    """)
                } else {
                    Text("Nothing has been logged since \(since).")
                }
            } else if offersFinish {
                // Read with the buttons: it names Finish only when Finish shows.
                Text("Finish keeps what you logged; Discard deletes the workout.")
            } else {
                Text("Nothing has been logged yet.")
            }
        }
    }
}

/// The heart rate from the Watch, leading in the bar from Start's first frame, a button that shows
/// or hides what is known of it (`HeartRateCard`): the newest reading, or that one is being
/// looked for, has stopped, isn't coming, or takes setting up (`HeartRateStatus`). With no Watch
/// to read one, or Apple Health off, there is nothing there.
struct WorkoutHeartRate: View {
    let session: AppSession
    let live: LiveWorkout
    /// Whether the bar shows it, without which its heart keeps still.
    let isShown: Bool
    /// The card's, and this button's.
    let touches: TouchRegions
    /// Each of VoiceOver's escapes from the card comes back here.
    let escapes: Int
    @Binding var isCardOpen: Bool

    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    /// When the status last changed by itself, which draws it again.
    @State private var shownAt = Date.distantPast
    @State private var last = KeptStatus()
    @AccessibilityFocusState private var isFocused: Bool

    var body: some View {
        let now = max(shownAt, .now)
        let status = status(at: now)
        ZStack {
            if let face = status.face(locale: locale) {
                HeartRateButton(
                    face,
                    spoken: status.spoken(at: now, locale: locale),
                    isOn: isCardOpen,
                    action: { isCardOpen.toggle() },
                )
                .touchRegion(touches)
                .environment(\.heartsBeat, isShown)
                .accessibilityIdentifier("workout.heartRate")
                .accessibilityFocused($isFocused)
                .transition(.opacity)
            }
        }
        .animation(.fade, value: status == .none)
        .hiddenBehindDrawer()
        .onChange(of: escapes) { isFocused = true }
        .task(id: Wait(signals: session.shownHeartRateSignals, from: shownAt)) {
            guard let next = session.shownHeartRateSignals?.nextChange(after: max(shownAt, .now)),
                  await (try? Task.sleep(
                      for: .seconds(next.timeIntervalSinceNow),
                      tolerance: .zero,
                  )) != nil
            else { return }
            shownAt = max(.now, next)
        }
        // Answered since, perhaps, in the Health app or the system's settings.
        .task(id: scenePhase) {
            if scenePhase == .active {
                await session.health.refreshAsksForHeartRate()
                // A ride's target may name one, with no Watch in the workout yet.
                await session.health.refreshHeartRateZones()
            }
        }
    }

    /// The workout's own session is gone as it ends, so the last status holds while the bar fades.
    private func status(at now: Date) -> HeartRateStatus {
        if session.workoutSession?.id == live.workoutSession.id,
           let signals = session.shownHeartRateSignals
        {
            last.status = signals.status(at: now)
        }
        return last.status
    }

    private struct Wait: Equatable {
        let signals: HeartRateSignals?
        let from: Date
    }
}

/// The status last drawn, read, not observed, so keeping it redraws nothing.
final class KeptStatus {
    var status = HeartRateStatus.none
}

/// The workout's time, in the bar, which a tap pauses or resumes, flashing the icon of what it
/// did (`WorkoutTimeLabel.Flash`). It ticks on the elapsed time's whole seconds while running,
/// and draws once while paused.
struct WorkoutTimeKey: View {
    let workoutSession: WorkoutSession
    /// The screen's pause or resume (`WorkoutScreen.togglePause()`), which animates the key.
    let togglePause: () -> Void

    @Environment(\.locale) private var locale
    /// The moment the time is drawn for: now, as each whole second of it comes (`tick()`).
    @State private var shownAt = Date.now
    /// The icon the last tap is flashing.
    @State private var flash: WorkoutTimeLabel.Flash?

    var body: some View {
        Button {
            flash = workoutSession.isPaused ? .resumed : .paused
            togglePause()
        } label: {
            label(at: workoutSession.pausedAt ?? shownAt)
        }
        // A tap mid-flash changes the icon, which starts the time again.
        .task(id: flash) {
            guard flash != nil,
                  await (try? Task.sleep(for: .seconds(WorkoutTimeLabel.Flash.length))) != nil
            else { return }
            flash = nil
        }
        .hiddenBehindDrawer()
        .accessibilityIdentifier("workout.time")
        .task(id: Ticking(clockStart: workoutSession.clockStart, runs: workoutSession.runs)) {
            await tick()
        }
    }

    /// Sets `shownAt` now, then at each whole second of the elapsed time while it runs. Not a
    /// `TimelineView`: one in a bar item and one ticking in the screen ("Start in") rendered
    /// each other's hosts in a layout loop, holding the main thread a quarter second after each
    /// tick, the time showing late (UIKit's layout feedback loop debugger).
    private func tick() async {
        shownAt = .now
        guard workoutSession.runs else { return }
        while true {
            let next = workoutSession.nextSecond(after: shownAt)
            let wait = next.timeIntervalSinceNow
            if wait > 0 {
                guard await (try? Task.sleep(for: .seconds(wait), tolerance: .zero)) != nil
                else { return }
            }
            // Woken a hair early, the time still turns over: never drawn short of `next`.
            shownAt = max(.now, next)
        }
    }

    private func label(at date: Date) -> some View {
        let elapsed = workoutSession.elapsed(at: date)
        return WorkoutTimeLabel(
            WorkoutSession.elapsedText(elapsed, locale: locale),
            isPaused: workoutSession.isPaused,
            flash: flash,
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(workoutSession.isPaused ? "Resume" : "Pause")
        .accessibilityValue(WorkoutSession.spokenElapsed(elapsed, locale: locale))
    }
}

/// What the time's ticking runs on: a pause, a resume, or the end starts it again.
private struct Ticking: Equatable {
    let clockStart: Date
    let runs: Bool
}

extension WorkoutSession {
    /// Whether its time is running on: in progress and not paused.
    fileprivate var runs: Bool {
        isInProgress && !isPaused
    }
}
