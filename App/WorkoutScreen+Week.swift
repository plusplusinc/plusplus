import DesignSystem
import SwiftUI

extension WorkoutScreen {
    /// Close under the workout's name, what it needs, as a Workouts row writes it, every piece
    /// named: "Dumbbells, Barbell, Pull-up bar" in gray, wrapping where it must. Plain words,
    /// not capsules, so the day under it is the one thing there shaped like a button
    /// (decided 2026-12-03). None on a workout that needs nothing.
    @ViewBuilder var equipmentLine: some View {
        let names = workout.exercises.map(\.exercise).equipment.map(\.name)
        if !names.isEmpty {
            Text(names.joined(separator: ", "))
                .font(.ppRowDetail)
                .foregroundStyle(.pp(.textSecondary))
                .contentTransition(.opacity)
                .animation(.fade, value: names)
                .padding(.top, -Spacing.sm)
                .accessibilityIdentifier("workout.equipment")
                .transition(.opacity)
        }
    }

    /// Under the workout's name and its equipment, in the order a Workouts row gives them: when
    /// the workout comes up next in the routine, as Routine's and Workouts' rows say it
    /// (`WorkoutNext.screenLine(of:)`): "Today" in green, "Thursday", "Next Wednesday", or
    /// "Wednesday, Dec 16" in gray, "Done
    /// today" in purple, "Not scheduled" quieter, before any day is chosen too. None on a workout
    /// with no exercise yet, which comes in with its first, as the equipment does, nor while a
    /// routine waits for the log. A tap opens a menu (`NextMenu`): "View routine" for a workout in
    /// the routine's order, "Add to routine" for one not in it (`goToRoutine(adding:)`). It fades
    /// at Start, keeping its room so nothing below moves, and comes back once the workout ends.
    /// Between Start's beats and End's it is out of sight, so it isn't worked out: its room holds
    /// with the words it last had (`keptNextLine`).
    @ViewBuilder var nextLine: some View {
        if !workout.exercises.isEmpty {
            let line = isNextLineAway ? keptNextLine.line : workedOutNextLine
            let isInRoutine = session.weekPlan.order.contains(workout.id)
            let isShown = phase == .idle && line != nil
            NextMenu(
                line?.next ?? .notScheduled,
                spoken: line?.spoken ?? "",
                item: isInRoutine ? .viewRoutine : .addToRoutine,
            ) { goToRoutine(adding: !isInRoutine) }
                // Under the equipment, a step closer to it than the rows are below, so the name,
                // the equipment, and the day read as one heading; right under the name, the
                // whole gap, clear of the name's `_`.
                .padding(
                    .top,
                    workout.exercises.map(\.exercise).equipment.isEmpty ? 0 : -Spacing.xs,
                )
                .opacity(isShown ? 1 : 0)
                .animation(.fade, value: isShown)
                .allowsHitTesting(isShown)
                .accessibilityHidden(!isShown)
                .accessibilityIdentifier("workout.next")
                .transition(.opacity)
        }
    }

    /// Whether a workout runs, past Start's beats and short of End's: the line faded out as Start
    /// began and fades in only once End's have played, so in between nothing draws it.
    private var isNextLineAway: Bool {
        switch phase {
        case .idle, .starting, .ending: false
        case .running, .timing, .held, .movingOn, .closing, .fadingOn, .resting: true
        }
    }

    /// The line as the routine reads now, kept for while it is away.
    private var workedOutNextLine: (next: WorkoutRow.Next, spoken: String)? {
        let line = WorkoutNext(session, calendar: .current).screenLine(of: workout.id)
        keptNextLine.line = line
        return line
    }

    /// Routine, by the drawer's way, as a finish goes to Log (`showThroughDrawer`): once the menu
    /// has folded away (`menuGone`), the drawer opens, its mark slides to Routine, and it closes
    /// over Routine. `adding` first puts the
    /// workout last in the order (`AppSession.addToWeek(_:)`), and its row enters once Routine
    /// shows. With VoiceOver it goes straight there, as the drawer's other ways do. On a workout
    /// pushed onto Routine, Routine is under it: back returns there, an added row entering once
    /// the pop has slid Routine in (`AppSession.popToWeek(adding:)`).
    private func goToRoutine(adding: Bool) {
        guard session.screen != .weekWorkout else {
            session.popToWeek(adding: adding)
            return
        }
        if adding {
            session.addToWeek(workout.id, arrivesOnShow: true)
        }
        if voiceOver {
            session.showWeek()
        } else {
            session.showThroughDrawer(.week, after: Self.menuGone, reduceMotion: reduceMotion)
        }
    }

    /// From a menu item's tap to the menu having folded back into the line, before the drawer
    /// opens: opened at once, the drawer slid the screen out while the menu's glass still
    /// faded over the equipment. Measured on the simulator, the fold has made 95% of its change
    /// 0.11 s after the tap; a faint trace of its glass lingers to about 0.5 s, under the
    /// drawer's slide.
    static let menuGone: Duration = .milliseconds(250)
}

/// The workout screen's line under the name as last worked out, read, not observed, so keeping
/// it redraws nothing: while a workout runs, its room holds with these words.
final class KeptNextLine {
    var line: (next: WorkoutRow.Next, spoken: String)?
}
