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

    /// Plays the arriving row's beats (`RailArrival`), as an added exercise's on the workout
    /// screen: a breath after the add, or after a scroll to "Add workout" if it is out of sight
    /// once what covered the list (`covered` after `added`) has gone, its row enters. One no
    /// longer in the order, a created workout left empty, has nothing to enter.
    func enterArriving(added: ContinuousClock.Instant, waitingFor covered: Duration) {
        guard let id = arriving else { return }
        guard session.weekPlan.order.contains(id) else {
            arriving = nil
            return
        }
        Task {
            await RailArrival.play(pausing: WorkoutScreen.addPause) {
                arriving == id
            } reachEnd: {
                guard !isListEndInView || !isAddRowInView else { return }
                try? await Task.sleep(until: added + covered, tolerance: .zero, clock: .continuous)
                withAnimation(.scroll) {
                    // The list's end, inside its card, and the page's, where it scrolls.
                    scrollPosition.scrollTo(edge: .bottom)
                    pagePosition.scrollTo(edge: .bottom)
                }
                try? await Task.sleep(for: WorkoutScreen.scrollLanding, tolerance: .zero)
            } enter: {
                // The entry times the row; the bars around it take their new scale on `.snappy`.
                var transaction = Transaction(animation: reduceMotion ? nil : .snappy)
                transaction.isRailEntry = true
                withTransaction(transaction) { arriving = nil }
            } entered: { }
        }
    }
}
