import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// End, in the bar while a workout is in progress, and held there, asking nothing, while a
/// finish holds the screen still; it only asks: the workout pauses and the screen presents its
/// dialog, whose choices are to finish the workout session or discard it (`EndAsk`).
struct EndButton: View {
    let action: () -> Void

    var body: some View {
        Button("End", action: action)
            .accessibilityLabel("End workout")
            .hiddenBehindDrawer()
    }
}

/// What a workout screen's dialog asks about ending its workout.
enum EndQuestion: Equatable {
    /// End was tapped: how to end it.
    case end
    /// Nothing has been logged for two hours: whether it is done (`WorkoutScreen.askIfDone()`).
    case leftOpen(LeftOpen)

    var isLeftOpen: Bool {
        self != .end
    }
}

/// What End's dialog asks and chooses between, a workout screen's own finish and discard; and
/// `keepGoing`, run whenever the dialog goes, which does nothing once either has ended the
/// workout. A workout pushed on the Workouts screen hands them to that screen, which presents the
/// dialog outside its navigation stack (`endWorkoutDialog`).
struct EndChoices {
    let question: EndQuestion
    let finish: () -> Void
    let discard: () -> Void
    let keepGoing: () -> Void
}

extension View {
    /// End's dialog for a pushed workout, showing while `choices` holds its screen's.
    func endWorkoutDialog(
        choosing choices: Binding<EndChoices?>,
        session: AppSession,
    ) -> some View {
        let asked = choices.wrappedValue
        return endWorkoutDialog(
            asking: asked?.question,
            dismissed: {
                let asked = choices.wrappedValue
                choices.wrappedValue = nil
                asked?.keepGoing()
            },
            session: session,
            finish: { asked?.finish() },
            discard: { asked?.discard() },
        )
    }

    /// Asks whether to finish the workout and keep it, or discard it, with `finish` and
    /// `discard` the screen's; the scratch app's dialog. Attached to the whole screen,
    /// navigation stack included, so iOS shows it centered: attached to Finish or to the stack's
    /// content, it came as a popover with an arrow. It shows while there is a `question`.
    /// `dismissed` runs however it goes, the only word of a tap outside it, and after a button's
    /// action has run (Apple's documentation), so a Finish has already ended the workout.
    func endWorkoutDialog(
        asking question: EndQuestion?,
        dismissed: @escaping () -> Void,
        session: AppSession,
        finish: @escaping () -> Void,
        discard: @escaping () -> Void,
    ) -> some View {
        modifier(EndWorkoutDialog(
            question: question,
            dismissed: dismissed,
            session: session,
            finish: finish,
            discard: discard,
        ))
    }
}

/// End's dialog, a modifier with a body of its own: the dialog's buttons are built as that body
/// runs, open or not, and they read the workout session, which each set logged changes. Read in
/// the screen's body, every set drew that whole screen again, the list a workout covers included.
///
/// Of a workout left open, it asks whether it is done, with End's own words for the answers:
/// Finish workout, or, with nothing logged to keep, Discard workout, as End offers then.
private struct EndWorkoutDialog: ViewModifier {
    let question: EndQuestion?
    let dismissed: () -> Void
    let session: AppSession
    let finish: () -> Void
    let discard: () -> Void
    @Environment(\.locale) private var locale

    func body(content: Content) -> some View {
        let offersFinish = session.workoutSession?.offersFinish == true
        let isLeftOpen = question?.isLeftOpen == true
        content.confirmationDialog(
            isLeftOpen ? "Are you done with this workout?" : "End this workout?",
            isPresented: Binding { question != nil } set: { isPresented in
                if !isPresented {
                    dismissed()
                }
            },
            titleVisibility: .visible,
        ) {
            // Only with something to keep: until a set is done, it can only be discarded.
            if offersFinish {
                Button("Finish workout", action: finish)
            }
            if !isLeftOpen || !offersFinish {
                Button("Discard workout", role: .destructive, action: discard)
            }
            Button("Keep going", role: .cancel) { }
        } message: {
            if case let .leftOpen(open) = question {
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

/// The workout's time, in the bar, which a tap pauses or resumes. It ticks on the elapsed
/// time's whole seconds while running, and draws once while paused.
struct WorkoutTimeKey: View {
    let workoutSession: WorkoutSession
    /// The screen's pause or resume (`WorkoutScreen.togglePause()`), which animates the key.
    let togglePause: () -> Void

    @Environment(\.locale) private var locale
    /// The moment the time is drawn for: now, as each whole second of it comes (`tick()`).
    @State private var shownAt = Date.now

    var body: some View {
        Button(action: togglePause) {
            label(at: workoutSession.pausedAt ?? shownAt)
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
