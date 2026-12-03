import DesignSystem
import SwiftUI
import WorkoutStore

extension WeekScreen {
    /// Turns Shuffle on or off. The rows go straight to their new places in one move on
    /// `.rearrange`: on, Shuffle's fresh deal; off, the loop's order. No haptic: the switch is
    /// the tap. With Reduce Motion the new order crossfades in on `.fade`.
    func choose(_ ordering: WeekPlan.Ordering) {
        withAnimation(reduceMotion ? .fade : .rearrange) {
            orderFades += 1
            session.chooseOrdering(ordering)
        }
    }
}
