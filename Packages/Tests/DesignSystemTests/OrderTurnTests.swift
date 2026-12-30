import Testing
@testable import DesignSystem

/// A switch's turn to another order, as Routine's Shuffle: which order ends up chosen and whether
/// the grips are back, however the switch is tapped or the screen left. What the rows draw as
/// they move is `ReorderStackSnapshotTests`'.
@Suite("Order turn")
struct OrderTurnTests {
    private nonisolated enum Order {
        case loop
        case shuffle
    }

    /// The orders chosen, in turn, and a word as each is.
    private final class Chosen {
        private(set) var orders: [Order] = []
        private let (words, continuation) = AsyncStream.makeStream(of: Void.self)

        func choose(_ order: Order) {
            orders.append(order)
            continuation.yield()
        }

        /// Returns once an order is chosen, before or after the call.
        func next() async {
            for await _ in words {
                break
            }
        }
    }

    private func tap(_ order: Order, _ turn: OrderTurn<Order>, _ chosen: Chosen) {
        turn.play(
            to: order,
            gripsGoFirst: order == .shuffle,
            reduceMotion: false,
            choose: chosen.choose,
        )
    }

    @Test("Turned back while the grips go, only the second order is chosen, and the grips return")
    func secondTapWins() async {
        let turn = OrderTurn<Order>(gripsGo: .zero, move: .zero)
        let chosen = Chosen()
        tap(.shuffle, turn, chosen)
        #expect(turn.shown == .shuffle)
        tap(.loop, turn, chosen)
        #expect(turn.shown == .loop)
        #expect(turn.isPlaying)
        await turn.sequence.ended()
        #expect(chosen.orders == [.loop])
        #expect(!turn.isPlaying)
    }

    @Test("Turned back while the rows move, they stay on their cards until the second turn ends")
    func secondTapMidMove() async {
        // A move with no end of its own, which only the second tap can cut short.
        let turn = OrderTurn<Order>(gripsGo: .zero, move: .seconds(3600))
        let chosen = Chosen()
        tap(.shuffle, turn, chosen)
        await chosen.next()
        #expect(turn.step == .moving)
        tap(.loop, turn, chosen)
        #expect(turn.step == .gripsGoing(to: .loop, isMoving: true))
        turn.finish(choosing: chosen.choose)
        #expect(chosen.orders == [.shuffle, .loop])
        #expect(!turn.isPlaying)
    }

    @Test("The screen left while the grips go still chooses the order the switch shows, once")
    func leftMidTurn() async {
        let turn = OrderTurn<Order>(gripsGo: .zero, move: .zero)
        let chosen = Chosen()
        tap(.shuffle, turn, chosen)
        turn.finish(choosing: chosen.choose)
        #expect(chosen.orders == [.shuffle])
        await turn.sequence.ended()
        #expect(chosen.orders == [.shuffle])
        #expect(!turn.isPlaying)
        // Left with no turn playing, it chooses nothing.
        turn.finish(choosing: chosen.choose)
        #expect(chosen.orders == [.shuffle])
    }
}
