import DesignSystem
import SwiftUI

extension WorkoutScreen {
    /// Under the workout's name, one line: when it is next, at the leading edge (`nextLine`),
    /// and what it needs, at the trailing edge (`equipmentLine`), the equipment's first line
    /// level with the day's words, as a Workouts row sets its equipment to the right. At the
    /// accessibility sizes, where the two can't share a line, the equipment goes under the day.
    @ViewBuilder var nextAndEquipment: some View {
        if dynamicTypeSize.isAccessibilitySize {
            nextLine
            equipmentLine
        } else {
            // The labels come within a small gap of the day before they wrap.
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                nextLine
                    .fixedSize()
                    .layoutPriority(1)
                Spacer(minLength: 0)
                equipmentLine
            }
        }
    }

    /// What the workout needs, every piece named, each in a tight rectangle (`Tags`),
    /// wrapping where they must: not capsules, so the day beside them is the one thing there
    /// shaped like a button (decided 2026-12-03). None on a workout that needs nothing.
    @ViewBuilder var equipmentLine: some View {
        let names = workout.exercises.map(\.exercise).equipment.map(\.name)
        if !names.isEmpty {
            Tags(names, endsTrailing: !dynamicTypeSize.isAccessibilitySize)
                .accessibilityIdentifier("workout.equipment")
                .transition(.opacity)
        }
    }

    /// Under the workout's name, the equipment beside it (`nextAndEquipment`): when the workout
    /// comes up next in the routine, as Routine's and Workouts' rows say it
    /// (`WorkoutNext.screenLine(of:)`): "Today" in green, "Thursday", "Next Wednesday", or
    /// "Wednesday, Dec 16" in white, "Done
    /// today" in purple, "Not scheduled" in white, before any day is chosen too. None on a workout
    /// with no exercise yet, which comes in with its first, as the equipment does, nor while a
    /// routine waits for the log. A tap opens a menu (`NextMenu`): "View routine" for a workout in
    /// the routine's order, "Add to routine" for one not in it (`goToRoutine(adding:)`). It fades
    /// as Start's first exercise grows, not at the press, keeping its room so nothing below
    /// moves, and comes back once the workout ends.
    /// Between Start's beats and End's it is out of sight, so it isn't worked out: its room holds
    /// with the words it last had (`keptNextLine`).
    @ViewBuilder var nextLine: some View {
        if !workout.exercises.isEmpty {
            let line = isNextLineAway ? keptNextLine.line : workedOutNextLine
            let isInRoutine = session.weekPlan.order.contains(workout.id)
            let isShown = phase == .idle && line != nil
            // Through Start's press it stays, and fades as the first exercise grows: fading at
            // the press, the grow read as waiting for it (Dave, 2026-12-03).
            let isDrawn = isShown || (phase == .starting(.pressed) && line != nil)
            NextMenu(
                line?.next ?? .notScheduled,
                spoken: line?.spoken ?? "",
                item: isInRoutine ? .viewRoutine : .addToRoutine,
            ) { goToRoutine(adding: !isInRoutine) }
                .opacity(isDrawn ? 1 : 0)
                .animation(.fade, value: isDrawn)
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
