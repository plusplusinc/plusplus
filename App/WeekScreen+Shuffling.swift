import DesignSystem
import SwiftUI
import WorkoutStore

extension WeekScreen {
    /// Swaps the rows make as Shuffle turns on, before they land on its order.
    static let shuffleSwaps = 3

    /// Turns Shuffle on or off.
    ///
    /// On, the rows shuffle: `shuffleSwaps` quick swaps of two rows, each on `.quickChange`
    /// with a `.slotPassed` tick, then they land on Shuffle's fresh draw on `.quickChange` with
    /// `.rowPlaced`, each beat `Motion.quickChange` after the last, 0.6 s in all. Off, they move
    /// to the loop's order on `.tapChange`. With Reduce Motion the rows hold still through the
    /// same ticks and the new order crossfades in on `.fade` as they land; turned off, it
    /// crossfades at once.
    func choose(_ ordering: WeekPlan.Ordering) {
        shuffleTask?.cancel()
        let from = session.weekRows()
        guard ordering == .shuffle, from.count > 1 else {
            withAnimation(reduceMotion ? .fade : .tapChange) {
                shuffling = nil
                orderFades += 1
                session.chooseOrdering(ordering)
            }
            return
        }
        shuffling = from
        session.chooseOrdering(ordering)
        shuffleTask = Task {
            var shown = from
            var lastSwap: Set<Int> = []
            for _ in 0 ..< Self.shuffleSwaps {
                // Two rows that weren't the last swap's pair, so no swap undoes the one before.
                var pair: Set<Int>
                repeat {
                    pair = Set((0 ..< shown.count).shuffled().prefix(2))
                } while pair == lastSwap && shown.count > 2
                lastSwap = pair
                let sorted = pair.sorted()
                shown.swapAt(sorted[0], sorted[1])
                if !reduceMotion {
                    withAnimation(.quickChange) { shuffling = shown }
                }
                shuffleSwaps += 1
                try? await Task.sleep(for: .seconds(Motion.quickChange), tolerance: .zero)
                guard !Task.isCancelled else { return }
            }
            withAnimation(reduceMotion ? .fade : .quickChange) {
                shuffling = nil
                orderFades += 1
            }
            shuffleLandings += 1
        }
    }
}
