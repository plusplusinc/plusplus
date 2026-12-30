import Testing
@testable import DesignSystem

/// A switch's turn to another order, as Routine's Shuffle: how long the rows ride on their cards,
/// however the switch is tapped or the screen left. What they draw as they move is
/// `ReorderStackSnapshotTests`'.
@Suite("Order turn")
struct OrderTurnTests {
    @Test("Turned back while the rows move, they stay on their cards until the second turn ends")
    func secondTapMidMove() async {
        let turn = OrderTurn(move: .zero)
        turn.play(reduceMotion: false) { }
        turn.play(reduceMotion: false) { }
        #expect(turn.isMoving)
        await turn.sequence.ended()
        #expect(!turn.isMoving)
    }

    @Test("The screen left while the rows move, none is on a card when it is back")
    func leftMidTurn() {
        // A move with no end of its own.
        let turn = OrderTurn(move: .seconds(3600))
        turn.play(reduceMotion: false) { }
        turn.finish()
        #expect(!turn.isMoving)
    }

    @Test("With Reduce Motion, no row rides on a card, the turn before this one's included")
    func reduceMotion() {
        let turn = OrderTurn(move: .seconds(3600))
        turn.play(reduceMotion: false) { }
        turn.play(reduceMotion: true) { }
        #expect(!turn.isMoving)
    }
}
