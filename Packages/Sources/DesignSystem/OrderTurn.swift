import SwiftUI

/// A `ReorderStack`'s turn to another order from a switch, as Routine's Shuffle: the order is
/// chosen at the tap, and its rows ride on held cards until they have landed. A tap while they
/// move turns them from where they are, on their cards until the newer move's end.
@Observable
public final class OrderTurn {
    /// Whether the rows ride on held cards, for the move's length. Set in the move's own
    /// transaction, so the cards rise with it.
    public private(set) var isMoving = false
    @ObservationIgnored let sequence = SequenceTask()
    private let move: Duration

    public convenience init() {
        self.init(move: .seconds(Motion.rearrange))
    }

    /// Internal so a test can shorten the move.
    init(move: Duration) {
        self.move = move
    }

    /// Runs `choose`, which changes the order, the rows moving to it on `.rearrange`; with Reduce
    /// Motion, at once, on `.fade`.
    public func play(reduceMotion: Bool, choose: () -> Void) {
        guard !reduceMotion else {
            finish()
            withAnimation(.fade) { choose() }
            return
        }
        withAnimation(.rearrange) {
            isMoving = true
            choose()
        }
        sequence.run { [self] in
            try await beat(until: .now + move)
            isMoving = false
        }
    }

    /// Ends the turn at once, with no motion, as the screen goes.
    public func finish() {
        sequence.cancel()
        isMoving = false
    }
}
