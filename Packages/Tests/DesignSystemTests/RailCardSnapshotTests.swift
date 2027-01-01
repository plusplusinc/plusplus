// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// A workout's rows in its sections' cards, the one line through them all, at rest and with a row
/// held over each kind of place a card has. Where a held row can land is unit-tested in
/// `RailCardTests`.
@Suite("Rail cards, drawn")
struct RailCardSnapshotTests {
    private static let width: CGFloat = 390

    private typealias Row = SnapshotRow

    private static let rows = [
        Row(title: "Push-up", detail: ["3 × 10 reps"]),
        Row(title: "Plank", detail: ["3 × 30s"]),
        Row(title: "Dumbbell bench press", detail: ["3 × 10 reps", "25 lb/side"]),
        Row(title: "Bulgarian split squat", detail: ["3 × 10 reps per side", "20 lb/side"]),
        Row(title: "Side plank", detail: ["3 × 30s per side"]),
    ]

    private static let names = [
        "Before anyone else is up",
        "Heavy, while the house is still quiet and the bench is free 🏋️",
        "",
        "Finisher",
    ]

    private static let ids = names.map { _ in UUID() }

    /// Two rows, a superset of two, one in a card with no name, and an empty card.
    private static let cards: [RailCard<UUID>] = [
        RailCard(id: ids[0], rows: [rows[0].id, rows[1].id]),
        RailCard(id: ids[1], rows: [rows[2].id, rows[3].id]),
        RailCard(id: ids[2], rows: [rows[4].id]),
        RailCard(id: ids[3], rows: []),
    ]

    /// Two supersets in one card, one right under the other, and a row in the next.
    private static let twoSupersets: [RailCard<UUID>] = [
        RailCard(id: ids[0], rows: rows[0 ... 3].map(\.id)),
        RailCard(id: ids[2], rows: [rows[4].id]),
    ]

    private func rail(
        _ cards: [RailCard<UUID>] = Self.cards,
        links: Set<UUID> = [Self.rows[2].id],
        isWorkingOut: Bool = false,
        holding drag: RailDragState<UUID>? = nil,
        regrouping: RailRegroupState<UUID>? = nil,
        offset: CGFloat = 0,
    ) -> some View {
        Rail(
            Self.rows,
            links: links,
            cards: cards,
            cardViews: RailCardViews(hidesEmpty: isWorkingOut) { id in
                let name = zip(Self.ids, Self.names).first { $0.0 == id }?.1 ?? ""
                SectionHead(id, name: name, isEditable: !isWorkingOut)
            } empty: { _ in
                AddExerciseRow { }
            },
            drag: drag,
            regrouping: regrouping,
            cardOffset: offset,
        ) { row in
            RowLabel(row).railRow()
        } end: {
            FloatingButtonRoom()
        }
        .onSnapshotScreen()
    }

    /// The row at `lifted` held over `slot`, its card `offset` below the gap.
    private func rail(
        _ cards: [RailCard<UUID>] = Self.cards,
        links: Set<UUID> = [Self.rows[2].id],
        lifting lifted: Int,
        from origin: RailSlot<UUID>,
        over slot: RailSlot<UUID>,
        offset: CGFloat,
    ) -> some View {
        rail(
            cards,
            links: links,
            holding: RailDragState(
                lifted: Self.rows[lifted].id,
                origin: origin,
                slot: slot,
                isPaired: false,
                shift: 0,
                grab: 20,
            ),
            offset: offset,
        )
    }

    @Test("At rest: a name that wraps, a card with no name, and an empty one")
    func atRest() {
        assertThemedSnapshots(of: rail(), width: Self.width, includingLight: true)
    }

    @Test("In a workout, a card with no name has no placeholder, and an empty one isn't there")
    func inAWorkout() {
        assertThemedSnapshots(of: rail(isWorkingOut: true), width: Self.width, atLargestSize: false)
    }

    /// The same row, over the two places nearest each other: the card with the gap is the one it
    /// would land in.
    @Test("A row held at the end of its card, then at the start of the next")
    func acrossAnEdge() {
        let own = RailSlot.before(Self.rows[1].id, card: Self.ids[0])
        let end = RailSlot.before(Self.rows[2].id, card: Self.ids[0])
        let start = RailSlot.before(Self.rows[2].id, card: Self.ids[1])
        assertThemedSnapshots(
            of: rail(lifting: 0, from: own, over: end, offset: 16),
            width: Self.width,
            testName: "endOfACard",
        )
        assertThemedSnapshots(
            of: rail(lifting: 0, from: own, over: start, offset: -16),
            width: Self.width,
            testName: "startOfTheNext",
        )
    }

    /// One held right above it, its shadow over the +: the line it draws there breaks too.
    @Test("An empty card between two: the line stops above its + and starts again below it")
    func emptyBetweenTwo() {
        let cards = [
            RailCard(id: Self.ids[0], rows: Self.rows[0 ... 1].map(\.id)),
            RailCard(id: Self.ids[3], rows: []),
            RailCard(id: Self.ids[1], rows: Self.rows[2 ... 4].map(\.id)),
        ]
        let own = RailSlot.before(Self.rows[2].id, card: Self.ids[0])
        assertThemedSnapshots(of: rail(cards), width: Self.width)
        assertThemedSnapshots(
            of: rail(cards, lifting: 1, from: own, over: own, offset: 32),
            width: Self.width,
            atLargestSize: false,
            testName: "aboveTheEmptyCard",
        )
    }

    @Test("A card's only row held over the empty card, its own left empty")
    func overTheEmptyCard() {
        assertThemedSnapshots(
            of: rail(
                lifting: 4,
                from: RailSlot(.end, card: Self.ids[2]),
                over: RailSlot(.end, card: Self.ids[3]),
                offset: 8,
            ),
            width: Self.width,
        )
    }

    /// The card's last row, where the card has least room under it for the well.
    @Test(
        "Two supersets in a card, a row of one held: its well inside the card, and the other none",
    )
    func heldInASuperset() {
        let own = RailSlot.before(Self.rows[4].id, joining: .above, card: Self.ids[0])
        assertThemedSnapshots(
            of: rail(
                Self.twoSupersets,
                links: [Self.rows[0].id, Self.rows[2].id],
                lifting: 3,
                from: own,
                over: own,
                offset: 0,
            ),
            width: Self.width,
            includingLight: true,
        )
    }

    @Test("A superset's end node pressed in a card: the well inside the card")
    func nodeHeld() {
        let pair: Set = [Self.rows[2].id, Self.rows[3].id]
        assertThemedSnapshots(
            of: rail(
                Self.twoSupersets,
                links: [Self.rows[0].id, Self.rows[2].id],
                regrouping: RailRegroupState(
                    held: Self.rows[3].id,
                    reach: Self.rows[3].id,
                    fingerY: 0,
                    pickedUp: pair,
                ),
            ),
            width: Self.width,
            atLargestSize: false,
        )
    }
}

#endif
