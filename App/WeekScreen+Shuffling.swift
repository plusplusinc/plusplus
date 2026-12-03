import DesignSystem
import SwiftUI
import WorkoutStore

extension WeekScreen {
    /// Turns Shuffle on or off. The rows go straight to their new places in one move on
    /// `.rearrange`: on, Shuffle's fresh deal; off, the loop's order. Each row that moves rises
    /// onto a held card as it leaves, passes over the rows that stay, and settles as it arrives
    /// (`ReorderStack`'s `isRearranging`), all within the move. No haptic: the switch
    /// is the tap. With Reduce Motion nothing rises, and the new order crossfades in on `.fade`.
    func choose(_ ordering: WeekPlan.Ordering) {
        withAnimation(reduceMotion ? .fade : .rearrange) {
            isRearranging = !reduceMotion
            orderFades += 1
            session.chooseOrdering(ordering)
        }
        guard !reduceMotion else { return }
        rearranges += 1
        let turn = rearranges
        Task {
            // The cards are down by the move's end; this only stops a later hold's rows rising.
            try? await Task.sleep(for: .seconds(Motion.rearrange), tolerance: .zero)
            if rearranges == turn {
                isRearranging = false
            }
        }
    }
}
