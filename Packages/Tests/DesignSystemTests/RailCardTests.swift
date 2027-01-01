import Foundation
import Testing
@testable import DesignSystem

/// Where a row dragged on a rail with cards can land, from plain numbers.
@Suite("Rail cards")
struct RailCardTests {
    private static let warmUp = UUID()
    private static let heavy = UUID()
    private static let finisher = UUID()

    /// a and b in a card, c and d in the next, and an empty one under them.
    private let runs = [
        RailRun(card: warmUp, head: 40, rows: [("a", 64), ("b", 64)], foot: 16),
        RailRun(card: heavy, head: 52, rows: [("c", 64), ("d", 64)], foot: 16),
        RailRun(card: finisher, head: 52, rows: [], foot: 80),
    ]

    private let cards = [
        RailCard(id: warmUp, rows: ["a", "b"]),
        RailCard(id: heavy, rows: ["c", "d"]),
        RailCard(id: finisher, rows: [String]()),
    ]

    @Test("A card's end and the next one's start are two places, and an empty card is one")
    func candidates() {
        #expect(RailDrag.candidates(runs: runs, lifted: "a") == [
            .init(slot: .before("b", card: Self.warmUp), gapTop: 40),
            .init(slot: .before("c", card: Self.warmUp), gapTop: 104),
            .init(slot: .before("c", card: Self.heavy), gapTop: 172),
            .init(slot: .before("d", card: Self.heavy), gapTop: 236),
            .init(slot: RailSlot(.end, card: Self.heavy), gapTop: 300),
            .init(slot: RailSlot(.end, card: Self.finisher), gapTop: 368),
        ])
    }

    @Test("A card's only row, lifted, can go back to where it was")
    func onlyRowLifted() {
        let runs = [
            RailRun(card: Self.warmUp, head: 40, rows: [("a", 64)], foot: 16),
            RailRun(card: Self.heavy, head: 52, rows: [("c", 64)], foot: 16),
        ]
        let candidates = RailDrag.candidates(runs: runs, lifted: "a")
        let origin = RailDrag.origin(
            of: "a",
            in: ["a", "c"],
            card: Self.warmUp,
            candidates: candidates,
            groups: [:],
        )
        #expect(candidates.first?.gapTop == 40)
        #expect(origin == .before("c", card: Self.warmUp))
    }

    @Test("A superset at a card's end is joined from that card, never from the next one's start")
    func supersetAtACardsEnd() {
        let candidates = RailDrag.candidates(runs: runs, lifted: "d", groups: ["a": 0, "b": 0])
        #expect(candidates.map(\.slot).filter { $0.place == .before("c") } == [
            .before("c", joining: .above, card: Self.warmUp),
            .before("c", card: Self.warmUp),
            .before("c", card: Self.heavy),
        ])
    }

    @Test("Held between two cards, a row stays in the one it is in until well over the other")
    func heldAtTheEdge() {
        let candidates = RailDrag.candidates(runs: runs, lifted: "a")
        let end = RailSlot.before("c", card: Self.warmUp)
        let start = RailSlot.before("c", card: Self.heavy)
        // Halfway from the first card's last gap to the next one's first.
        let middle: CGFloat = (104 + 172) / 2
        #expect(RailDrag.candidate(for: middle, in: candidates, current: end) == end)
        #expect(RailDrag.candidate(for: middle, in: candidates, current: start) == start)
        #expect(RailDrag.candidate(for: 172, in: candidates, current: end) == start)
        #expect(RailDrag.candidate(for: 104, in: candidates, current: start) == end)
    }

    @Test("A held row shows in the card it is over, and no longer in its own")
    func cardsWhileHeld() {
        func rows(_ slot: RailSlot<String>) -> [[String]] {
            RailDrag.cards(cards, moving: "a", to: slot).map(\.rows)
        }
        #expect(rows(.before("c", card: Self.warmUp)) == [["b", "a"], ["c", "d"], []])
        #expect(rows(.before("c", card: Self.heavy)) == [["b"], ["a", "c", "d"], []])
        #expect(rows(RailSlot(.end, card: Self.heavy)) == [["b"], ["c", "d", "a"], []])
        #expect(rows(RailSlot(.end, card: Self.finisher)) == [["b"], ["c", "d"], ["a"]])
    }
}
