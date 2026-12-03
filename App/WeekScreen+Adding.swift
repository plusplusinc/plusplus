import DesignSystem
import SwiftUI
import WorkoutStore

extension WeekScreen {
    /// Adds a workout from the sheet to the order's end, its row waiting unseen as the sheet
    /// starts down, then entering once the sheet has gone.
    func add(_ id: Workout.ID) {
        let added = ContinuousClock.now
        arriving = id
        var plan = session.weekPlan
        plan.add(id)
        session.setWeekPlan(plan)
        isAdding = false
        enterArriving(added: added, waitingFor: WorkoutScreen.pickerGone)
    }

    /// Closes the sheet and pushes a new workout to be built; its row waits to enter until the
    /// pop brings Routine back (`onScreenArrival`).
    func create() {
        isAdding = false
        Task {
            await session.startNewInWeek()
            if session.screen == .weekWorkout {
                arriving = session.opened.id
            }
        }
    }

    /// Lets the arriving row enter, plainly: once what covered the list (`covered` after
    /// `added`) has gone, the list scrolls to its end if that is out of sight, then the row's
    /// place opens and it fades in, in one move on `.railChange`, the list's end held in sight
    /// as it grows, and a light impact as it lands. Each beat waits on a deadline, never an
    /// animation's completion, so no path leaves a row waiting. One no longer in the order, a
    /// created workout left empty, has nothing to enter. With Reduce Motion the list jumps, the
    /// place is there at once, and the row fades in (`ReorderStack`).
    func enterArriving(added: ContinuousClock.Instant, waitingFor covered: Duration) {
        guard let id = arriving else { return }
        guard session.weekPlan.order.contains(id) else {
            arriving = nil
            return
        }
        Task {
            try? await Task.sleep(until: added + covered, tolerance: .zero, clock: .continuous)
            guard arriving == id else { return }
            isEntering = true
            defer { isEntering = false }
            if !isListEndInView || !isAddRowInView {
                withAnimation(reduceMotion ? nil : .scroll) {
                    // The list's end, inside its card, and the page's, where it scrolls.
                    scrollPosition.scrollTo(edge: .bottom)
                    pagePosition.scrollTo(edge: .bottom)
                }
                if !reduceMotion {
                    try? await Task.sleep(for: .seconds(Motion.scroll), tolerance: .zero)
                }
            }
            guard arriving == id else { return }
            withAnimation(.railChange) { arriving = nil }
            try? await Task.sleep(for: .seconds(Motion.railChange), tolerance: .zero)
            landings += 1
        }
    }
}
