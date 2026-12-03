import DesignSystem
import SwiftUI

extension WorkoutScreen {
    /// Under the workout's name, drawn close under it, the equipment below: when the workout
    /// comes up next in the routine, as Routine's and Workouts' rows say it
    /// (`WorkoutNext.screenLine(of:)`): "Today" in green, "Thursday", "Next Wednesday", or
    /// "Wednesday, Dec 16" in gray, "Done
    /// today" in purple, "Not scheduled" quieter, before any day is chosen too. None on a workout
    /// with no exercise yet, which comes in with its first, as the equipment does, nor while a
    /// routine waits for the log. A tap opens a menu (`NextMenu`): "View routine" for a workout in
    /// the routine's order, "Add to routine" for one not in it (`goToRoutine(adding:)`). It fades
    /// at Start, keeping its room so nothing below moves, and comes back once the workout ends.
    @ViewBuilder var nextLine: some View {
        if !workout.exercises.isEmpty {
            let line = WorkoutNext(session, calendar: .current).screenLine(of: workout.id)
            let isInRoutine = session.weekPlan.order.contains(workout.id)
            let isShown = phase == .idle && line != nil
            NextMenu(
                line?.next ?? .notScheduled,
                spoken: line?.spoken ?? "",
                item: isInRoutine ? .viewRoutine : .addToRoutine,
            ) { goToRoutine(adding: !isInRoutine) }
                .padding(.top, -Spacing.sm)
                .opacity(isShown ? 1 : 0)
                .animation(.fade, value: isShown)
                .allowsHitTesting(isShown)
                .accessibilityHidden(!isShown)
                .accessibilityIdentifier("workout.next")
                .transition(.opacity)
        }
    }

    /// Routine, by the drawer's way, as a finish goes to Log (`showThroughDrawer`): once the menu
    /// has folded away (`menuGone`), the drawer opens, its mark slides to Routine, and it closes
    /// over Routine. `adding` first puts the
    /// workout last in the order (`AppSession.addToWeek(_:)`), and its row enters once Routine
    /// shows. With VoiceOver it goes straight there, as the drawer's other ways do. On a workout
    /// pushed onto Routine, Routine is under it: back returns there.
    private func goToRoutine(adding: Bool) {
        guard session.screen != .weekWorkout else {
            session.popWorkout()
            return
        }
        if adding {
            session.addToWeek(workout.id)
        }
        if voiceOver {
            session.showWeek()
        } else {
            session.showThroughDrawer(.week, after: Self.menuGone, reduceMotion: reduceMotion)
        }
    }

    /// From a menu item's tap to the menu having folded back into the line, before the drawer
    /// opens: opened at once, the drawer slid the screen out while the menu's glass still
    /// faded over the equipment.
    static let menuGone: Duration = .seconds(Motion.tapChange)
}
