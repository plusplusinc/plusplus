import DesignSystem
import SwiftUI
import WorkoutStore

extension WeekScreen {
    /// Adds a workout from the sheet to the order's end, its row waiting unseen as the sheet
    /// starts down, then entering as soon as its place is in sight and uncovered.
    func add(_ id: Workout.ID) {
        let added = ContinuousClock.now
        arriving = id
        session.addToWeek(id)
        isAdding = false
        enterArriving(added: added, waitingFor: Self.sheetClears(from: addDetent))
    }

    /// From a tap in Add workout to its sheet, going down, having uncovered the list's end, where
    /// an added row enters: about half its slide. Measured on the simulator, from the medium
    /// height the sheet's top passes the card's foot 0.10 to 0.13 s in and leaves the screen by
    /// 0.22 s; from the full height, it passes the foot of a row's place above Add workout about
    /// 0.18 s in and leaves the screen by 0.25 s, and a row let in at 0.15 s faded in half under
    /// it.
    static func sheetClears(from detent: PresentationDetent) -> Duration {
        detent == .large ? .milliseconds(200) : .milliseconds(150)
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

    /// Lets the arriving row enter, plainly: at once, the list scrolls to its end if that is out
    /// of sight, which shows above a medium sheet as it goes; then, once the scroll has landed
    /// and what covered the list's end (`covered` after `added`) has gone, the row's place opens
    /// and it fades in, in one move on `.railChange`, the list's end held in sight as it grows,
    /// so the whole row ends in sight, and a light impact as it lands. Each beat waits on a
    /// deadline, never an animation's completion, so no path leaves a row waiting. One no longer
    /// in the order, a created workout left empty, has nothing to enter. With Reduce Motion the
    /// list jumps, the place is there at once, and the row fades in (`ReorderStack`).
    func enterArriving(added: ContinuousClock.Instant, waitingFor covered: Duration) {
        guard let id = arriving else { return }
        guard session.weekPlan.order.contains(id) else {
            arriving = nil
            return
        }
        Task {
            var landed = added + covered
            if !isListEndInView || !isAddRowInView {
                withAnimation(reduceMotion ? nil : .scroll) {
                    // The list's end, inside its card, and the page's, where it scrolls.
                    scrollPosition.scrollTo(edge: .bottom)
                    pagePosition.scrollTo(edge: .bottom)
                }
                if !reduceMotion {
                    landed = max(landed, .now + .seconds(Motion.scroll))
                }
            }
            try? await Task.sleep(until: landed, tolerance: .zero, clock: .continuous)
            guard arriving == id else { return }
            isEntering = true
            defer { isEntering = false }
            withAnimation(.railChange) { arriving = nil }
            try? await Task.sleep(for: .seconds(Motion.railChange), tolerance: .zero)
            landings += 1
        }
    }
}
