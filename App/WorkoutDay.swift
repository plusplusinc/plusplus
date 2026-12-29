import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// In the top row, left of its last button: when the workout comes up next and how long it takes
/// or, on a finished one's page, the day it was and how long it took, the day a button opening the
/// workout's menu (`WorkoutMenu`). The workout's name takes the row over once it is under the bar.
/// As the page and the workout turn into each other, one day rolls to the other where it is.
struct WorkoutDay: View {
    let session: AppSession
    /// The finished workout showing, or nil for the open workout itself.
    let log: WorkoutSession.ID?
    /// Whether it shows; when it doesn't, it takes no taps and VoiceOver passes it.
    let isShown: Bool
    /// The workout's own words as last worked out, for when they aren't worth working out.
    var kept: (next: WorkoutRow.Next, spoken: String)?
    var openWorkout: (WorkoutSession) -> Void = { _ in }
    let openLog: (WorkoutSession.ID) -> Void

    /// Counts Add to routine's taps, each a light impact.
    @State private var routineAdds = 0
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    var body: some View {
        content
            .hiddenBehindDrawer()
            .accessibilityShown(isShown)
            .allowsHitTesting(isShown)
            // One leaves before the other comes, so the name and the day never print over each
            // other.
            .animation(isShown ? .fadeAfterOut : .fadeOut) { $0.opacity(isShown ? 1 : 0) }
            .animation(reduceMotion ? .fade : FinishedMotion.turn, value: log)
            .sensoryFeedback(.rowPlaced, trigger: routineAdds)
    }

    @ViewBuilder private var content: some View {
        if let log, let workoutSession = session.finishedWorkoutSession(log) {
            let workout = session.workout(of: workoutSession)?.id
            let day = FinishedDay(
                day: workoutSession.dayText(locale: locale),
                spoken: workoutSession.spokenDay(locale: locale),
                menu: workout.map { menu(of: $0, showing: workoutSession) },
            )
            BarDay(day, length: workoutSession.minutesText(locale: locale))
        } else if log == nil {
            let workout = session.current
            let days = WorkoutNext(session, calendar: .current)
            let line = kept ?? days.screenLine(of: workout.id, locale: locale)
            let next = line?.next ?? .notScheduled
            let menu = isShown ? menu(of: workout.id, showing: nil) : WorkoutMenu(next: next)
            BarDay(
                FinishedDay(day: "", spoken: line?.spoken ?? "", turnsTo: next, menu: menu),
                // The day alone: its time is in the menu too.
                short: FinishedDay(
                    day: "",
                    spoken: line?.spoken ?? "",
                    turnsTo: days.line(of: workout.id)?.next ?? next,
                    menu: menu,
                ),
                length: workout.length,
            )
        }
    }

    private func menu(of workout: Workout.ID, showing shown: WorkoutSession?) -> WorkoutMenu {
        let days = WorkoutNext(session, calendar: .current)
        return WorkoutMenu(
            showing: shown.map { .log($0.id) } ?? .workout,
            next: days.afterFinish(of: workout, locale: locale)?.next ?? .notScheduled,
            logs: session.logRows(of: workout, showing: shown?.id, locale: locale),
            addToRoutine: session.routine.order.contains(workout) ? nil : { addToRoutine(workout) },
            openWorkout: { shown.map(openWorkout) },
            openRoutine: {
                session.goToRoutine(voiceOver: voiceOver, reduceMotion: reduceMotion)
            },
            openLog: openLog,
        )
    }

    /// Add to routine, staying where it is (Dave, 2026-12-03): a light impact at the tap, and once
    /// the menu has folded away (`WorkoutScreen.menuGone`) the workout goes last in the order and
    /// the day's words roll from "Not scheduled" to the day it now comes up.
    private func addToRoutine(_ id: Workout.ID) {
        routineAdds += 1
        Task {
            try? await Task.sleep(for: WorkoutScreen.menuGone, tolerance: .zero)
            withAnimation(reduceMotion ? .fade : .roll) {
                session.addToRoutine(id)
            }
        }
    }
}
