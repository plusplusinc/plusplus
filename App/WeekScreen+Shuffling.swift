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
    /// starts and back once the rows land, and a day line's changing characters roll as the
    /// move starts (`rollsCharacters(on:)`). The switch flips at the tap; the plan changes as the
    /// rows
    /// move. No
    /// haptic: the switch is the tap. With Reduce Motion, all at once: nothing rises, and the new
    /// order crossfades in on `.fade`.
    func choose(_ ordering: WeekPlan.Ordering) {
        rearranges += 1
        let turn = rearranges
        guard !reduceMotion else {
            shuffleTurn = nil
            withAnimation(.fade) { session.chooseOrdering(ordering) }
            return
        }
        // A turn before this one still moving the rows keeps them on their cards.
        shuffleTurn = .gripsGoing(to: ordering, isMoving: isRearranging)
        Task {
            if ordering == .shuffle {
                try? await Task.sleep(for: .seconds(Motion.railChange), tolerance: .zero)
            }
            guard rearranges == turn else { return }
            withAnimation(.rearrange) {
                shuffleTurn = .moving
                session.chooseOrdering(ordering)
            }
            try? await Task.sleep(for: .seconds(Motion.rearrange), tolerance: .zero)
            guard rearranges == turn else { return }
            shuffleTurn = nil
        }
    }

    /// Whether the rows moving to Shuffle's new order ride on held cards, for the move's length.
    var isRearranging: Bool {
        switch shuffleTurn {
        case .moving: true
        case let .gripsGoing(_, isMoving): isMoving
        case nil: false
        }
    }

    /// What the switch shows ahead of the plan while a turn's grips go; nil, the plan's.
    var switchShows: WeekPlan.Ordering? {
        if case let .gripsGoing(ordering, _) = shuffleTurn {
            return ordering
        }
        return nil
    }
}

/// Where Shuffle's turn is (`WeekScreen.choose(_:)`): the grips are kept away, whatever the
/// plan, throughout.
enum ShuffleTurn: Equatable {
    /// The switch shows `to` ahead of the plan as the grips go, before the rows move;
    /// `isMoving` while a turn before this one still moves them.
    case gripsGoing(to: WeekPlan.Ordering, isMoving: Bool)
    /// The rows moving to the new order on held cards. Set in the move's own transaction, so
    /// the cards rise with it.
    case moving
}
