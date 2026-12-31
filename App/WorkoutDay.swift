import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// In the top row, left of its last button: when the workout comes up next or, on a finished one's
/// page, the day it was, one button opening the workout's menu (`BarDay`), whose heading has how
/// long it takes or took. As the page and the workout turn into each other, one day rolls to the
/// other where it is.
struct WorkoutDay: View {
    let session: AppSession
    /// The finished workout showing, or nil for the open workout itself.
    let log: WorkoutSession.ID?
    /// Whether it shows; when it doesn't, it takes no taps and VoiceOver passes it.
    let isShown: Bool
    /// When the open workout comes up next; not read on a log.
    var line: WorkoutNext.Line?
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

    /// One button for both, so its words roll from one's to the other's.
    @ViewBuilder private var content: some View {
        let workoutSession = log.flatMap(session.finishedWorkoutSession)
        if log == nil || workoutSession != nil {
            let line = line ?? WorkoutNext.Line(next: .notScheduled, spoken: "Not scheduled")
            let workout = workoutSession.map { session.workout(of: $0)?.id } ?? session.current.id
            // With its workout deleted there is no menu to head, so the bar has the length.
            let barLength = workout == nil ? workoutSession?.length : nil
            BarDay(
                workoutSession.map { .init(done: $0.dayText(locale: locale)) } ?? .init(line.next),
                detail: workoutSession == nil ? line.time : barLength?.shortLength(locale: locale),
                spoken: [
                    workoutSession?.spokenDay(locale: locale) ?? line.spoken,
                    barLength?.spokenLength(locale: locale),
                ].compactMap(\.self).joined(separator: ", "),
                // Its rows only while they can be opened.
                menu: workout.map {
                    isShown ? menu(of: $0, showing: workoutSession, line: line)
                        : WorkoutMenu(next: line.next)
                },
            )
            .accessibilityIdentifier(workoutSession == nil ? "workout.next" : "finished.day")
        }
    }

    /// `line` is the open workout's; the workout of a finished one has its own.
    private func menu(
        of workout: Workout.ID,
        showing shown: WorkoutSession?,
        line: WorkoutNext.Line,
    ) -> WorkoutMenu {
        // A log over the workout goes back to it as it was opened; from Log, it is opened afresh.
        let openedFrom = session.logInPlace == nil ? nil : session.openedFrom
        let next = shown == nil ? line.words
            : WorkoutNext(session, openedFrom: openedFrom, calendar: .current)
            .screenLine(of: workout, locale: locale)?.words ?? .notScheduled
        return WorkoutMenu(
            length: shown == nil ? session.current.length : nil,
            showing: shown.map { .log($0.id) } ?? .workout,
            next: next,
            subroutines: session.routine.subroutines.filter { $0.order.contains(workout) }
                .map { session.routine.name(of: $0.id) },
            logs: session.logRows(of: workout, showing: shown?.id, locale: locale),
            adding: adding(workout),
            openWorkout: { shown.map(openWorkout) },
            openRoutine: {
                session.goToRoutine(voiceOver: voiceOver, reduceMotion: reduceMotion)
            },
            openLog: openLog,
        )
    }

    /// The subroutines that `workout` can be added to, in the order of their cards.
    private func adding(_ workout: Workout.ID) -> WorkoutMenu.Adding? {
        let routine = session.routine
        let lacking = routine.subroutines.filter { !$0.order.contains(workout) }
        guard let first = lacking.first else { return nil }
        guard routine.subroutines.count > 1 else {
            return .toRoutine { addToRoutine(workout, in: first.id) }
        }
        return .toOne(of: lacking.map { .init(id: $0.id, name: routine.name(of: $0.id)) }) {
            addToRoutine(workout, in: $0)
        }
    }

    /// Add to routine, staying where it is (Dave, 2026-12-03): a light impact at the tap, and once
    /// the menu has folded away (`WorkoutScreen.menuGone`) the workout goes last in the order and
    /// the day's words roll from "Not scheduled" to the day it now comes up.
    private func addToRoutine(_ id: Workout.ID, in subroutine: Subroutine.ID) {
        routineAdds += 1
        Task {
            try? await Task.sleep(for: WorkoutScreen.menuGone, tolerance: .zero)
            withAnimation(reduceMotion ? .fade : .roll) {
                session.addToRoutine(id, in: subroutine)
            }
        }
    }
}
