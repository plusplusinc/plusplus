import DesignSystem
import SwiftUI
import WorkoutStore

extension WeekScreen {
    /// Turns Shuffle on or off in two moves, one after the other. On, the grips go first, their
    /// room closing (`OrderRow`, `.railChange`), then the rows move to Shuffle's fresh deal. Off,
    /// the rows move back to the loop's order first, then the grips come back. The rows go
    /// straight to their new places in one move on `.rearrange`, each that moves rising onto a
    /// held card's shadow as it leaves and settling as it arrives (`ReorderStack`'s
    /// `isRearranging`), as plain blocks: the lines between them fade where they are as the move
    /// starts and back once the rows land, and a day line's old word rolls to its new one as the
    /// move starts (`rollsWords(on:)`). The switch flips at the tap; the plan changes as the rows
    /// move. No
    /// haptic: the switch is the tap. With Reduce Motion, all at once: nothing rises, and the new
    /// order crossfades in on `.fade`.
    func choose(_ ordering: WeekPlan.Ordering) {
        rearranges += 1
        let turn = rearranges
        guard !reduceMotion else {
            switchShows = nil
            gripsAway = false
            isRearranging = false
            withAnimation(.fade) {
                orderFades += 1
                session.chooseOrdering(ordering)
            }
            return
        }
        switchShows = ordering
        gripsAway = true
        Task {
            if ordering == .shuffle {
                try? await Task.sleep(for: .seconds(Motion.railChange), tolerance: .zero)
            }
            guard rearranges == turn else { return }
            withAnimation(.rearrange) {
                isRearranging = true
                switchShows = nil
                session.chooseOrdering(ordering)
            }
            try? await Task.sleep(for: .seconds(Motion.rearrange), tolerance: .zero)
            guard rearranges == turn else { return }
            isRearranging = false
            gripsAway = false
        }
    }
}
