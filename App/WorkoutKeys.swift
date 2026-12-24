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

/// What End's dialog chooses between, a workout screen's own finish and discard; and `keepGoing`,
/// run whenever the dialog goes, which does nothing once either has ended the workout. A workout
/// pushed on the Workouts screen hands them to that screen, which presents the dialog outside
/// its navigation stack (`endWorkoutDialog`).
struct EndChoices {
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
            isPresented: Binding { choices.wrappedValue != nil } set: { isPresented in
                if !isPresented {
                    let asked = choices.wrappedValue
                    choices.wrappedValue = nil
                    asked?.keepGoing()
                }
            },
            session: session,
            finish: { asked?.finish() },
            discard: { asked?.discard() },
        )
    }

    /// Asks whether to finish the workout and keep it, or discard it, with `finish` and
    /// `discard` the screen's; the scratch app's dialog. Attached to the whole screen,
    /// navigation stack included, so iOS shows it centered: attached to Finish or to the stack's
    /// content, it came as a popover with an arrow. `isPresented` is set
    /// to false however it goes, the only word of a tap outside it, and after a button's action
    /// has run (Apple's documentation), so a Finish has already ended the workout.
    func endWorkoutDialog(
        isPresented: Binding<Bool>,
        session: AppSession,
        finish: @escaping () -> Void,
        discard: @escaping () -> Void,
    ) -> some View {
        modifier(EndWorkoutDialog(
            isPresented: isPresented,
            session: session,
            finish: finish,
            discard: discard,
        ))
    }
}

/// End's dialog, a modifier with a body of its own: the dialog's buttons are built as that body
/// runs, open or not, and they read the workout session, which each set logged changes. Read in
/// the screen's body, every set drew that whole screen again, the list a workout covers included.
private struct EndWorkoutDialog: ViewModifier {
    @Binding var isPresented: Bool
    let session: AppSession
    let finish: () -> Void
    let discard: () -> Void

    func body(content: Content) -> some View {
        content.confirmationDialog(
            "End this workout?",
            isPresented: $isPresented,
            titleVisibility: .visible,
        ) {
            // Only with something to keep: until a set is done, it can only be discarded.
            if session.workoutSession?.offersFinish == true {
                Button("Finish workout", action: finish)
            }
            Button("Discard workout", role: .destructive, action: discard)
            Button("Keep going", role: .cancel) { }
        } message: {
            // Read with the buttons: it names Finish only when Finish shows.
            if session.workoutSession?.offersFinish == true {
                Text("Finish keeps what you logged; Discard deletes the workout.")
            } else {
                Text("Nothing has been logged yet.")
            }
        }
    }
}

/// The heart rate from the Watch, left of the workout's time in the bar, not a button: the
/// newest reading of this workout's, by the rule the Watch's pages follow
/// (`HeartRate.shown(_:startedAt:at:)`), so it goes once one is too old. With none, nothing
/// shows, in the same room.
struct WorkoutHeartRate: View {
    let session: AppSession
    /// From when a reading is this workout's (`LiveWorkout.heartRateStart`).
    let start: Date

    @Environment(\.locale) private var locale
    /// The moment the reading is judged at: as it came, and once it goes stale.
    @State private var shownAt = Date.distantPast

    var body: some View {
        HeartRateLabel(beats)
            .hiddenBehindDrawer()
            .task(id: reading) {
                shownAt = .now
                guard let reading, reading.stale > shownAt else { return }
                let wait = reading.stale.timeIntervalSinceNow
                guard await (try? Task.sleep(for: .seconds(wait), tolerance: .zero)) != nil
                else { return }
                shownAt = max(.now, reading.stale)
            }
    }

    private var beats: String? {
        guard case let .reading(beats) = HeartRate.shown(
            reading,
            startedAt: start,
            at: shownAt,
            locale: locale,
        ) else { return nil }
        return beats
    }

    private var reading: HeartRate? {
        #if DEBUG
        LaunchOptions.heartRate ?? session.heartRate
        #else
        session.heartRate
        #endif
    }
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
    /// The icon the last tap is flashing, and how many taps there have been, each starting its
    /// flash's time again.
    @State private var flash: WorkoutTimeLabel.Flash?
    @State private var taps = 0

    var body: some View {
        Button {
            flash = workoutSession.isPaused ? .resumed : .paused
            taps += 1
            togglePause()
        } label: {
            label(at: workoutSession.pausedAt ?? shownAt)
        }
        .task(id: taps) {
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
