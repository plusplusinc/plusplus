import SwiftUI

/// A `ReorderStack`'s turn to another order from a toggle, as Shuffle in a subroutine's menu: the
/// grips are kept
/// away throughout, whatever the order, and the rows move on held cards. Its beats run on one held
/// sequence, which a newer turn cancels, so turned twice inside one turn, only the second order is
/// chosen.
@Observable
public final class OrderTurn<Order: Equatable & Sendable> {
    enum Step: Equatable {
        /// The toggle shows `to` ahead of the order as the grips go, before the rows move;
        /// `isMoving` while a turn before this one still moves them.
        case gripsGoing(to: Order, isMoving: Bool)
        /// The rows moving to the new order on held cards. Set in the move's own transaction, so
        /// the cards rise with it.
        case moving
    }

    private(set) var step: Step?
    @ObservationIgnored let sequence = SequenceTask()
    private let gripsGo: Duration
    private let move: Duration

    public convenience init() {
        self.init(gripsGo: .seconds(Motion.railChange), move: .seconds(Motion.rearrange))
    }

    /// Internal so a test can shorten the beats.
    init(gripsGo: Duration, move: Duration) {
        self.gripsGo = gripsGo
        self.move = move
    }

    /// Whether a turn is playing, which keeps the grips away.
    public var isPlaying: Bool {
        step != nil
    }

    /// Whether the rows ride on held cards, for the move's length.
    public var isMoving: Bool {
        switch step {
        case .moving: true
        case let .gripsGoing(_, isMoving): isMoving
        case nil: false
        }
    }

    /// What the toggle shows ahead of the order while the grips go; nil, the order's own.
    public var shown: Order? {
        if case let .gripsGoing(order, _) = step { order } else { nil }
    }

    /// Turns to `order`, `choose` making the change as the rows move, on `.rearrange`; with
    /// `gripsGoFirst`, once the grips have gone (`.railChange`). With Reduce Motion, at once, on
    /// `.fade`.
    public func play(
        to order: Order,
        gripsGoFirst: Bool,
        reduceMotion: Bool,
        choose: @escaping (Order) -> Void,
    ) {
        guard !reduceMotion else {
            sequence.cancel()
            step = nil
            withAnimation(.fade) { choose(order) }
            return
        }
        // A turn before this one still moving the rows keeps them on their cards.
        step = .gripsGoing(to: order, isMoving: isMoving)
        sequence.run { [self] in
            if gripsGoFirst {
                try await beat(until: .now + gripsGo)
            }
            // A turn cancelled before its first beat still starts.
            try Task.checkCancellation()
            withAnimation(.rearrange) {
                step = .moving
                choose(order)
            }
            try await beat(until: .now + move)
            step = nil
        }
    }

    /// Ends the turn at once, with no motion, as the screen goes: an order the toggle shows and
    /// the rows haven't taken yet is still chosen.
    public func finish(choosing choose: (Order) -> Void) {
        sequence.cancel()
        let pending = shown
        step = nil
        if let pending {
            choose(pending)
        }
    }
}
