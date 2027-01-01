import SwiftUI

// A rail's rows in runs: one for each card, or one for the whole rail without cards. Where
// everything on the rail is, and where a held row could land, is worked out from them, so a rail
// with cards and one without share their arithmetic.

/// Rows in one card on a rail (`Rail`): the card's id, and its rows' ids in order, none in an
/// empty one.
public nonisolated struct RailCard<RowID: Hashable>: Identifiable, Equatable {
    public let id: UUID
    public var rows: [RowID]

    public init(id: UUID, rows: [RowID]) {
        self.id = id
        self.rows = rows
    }
}

extension RailCard: Sendable where RowID: Sendable { }

/// What a rail's cards hold beside their rows, by the card's id: each one's head, and what an
/// empty one holds.
public struct RailCardViews<Head: View, Empty: View> {
    let hidesEmpty: Bool
    let head: (UUID) -> Head
    let empty: (UUID) -> Empty

    /// With `hidesEmpty`, as in a workout, an empty card is left out.
    public init(
        hidesEmpty: Bool = false,
        @ViewBuilder head: @escaping (UUID) -> Head,
        @ViewBuilder empty: @escaping (UUID) -> Empty,
    ) {
        self.hidesEmpty = hidesEmpty
        self.head = head
        self.empty = empty
    }
}

extension RailCardViews where Head == EmptyView, Empty == EmptyView {
    public static var none: Self {
        Self { _ in EmptyView() } empty: { _ in EmptyView() }
    }
}

/// A card's rows, or the whole rail's, with their heights, and the heights of what is above them
/// and below them in it: the card's head, the gap over the card with it, and its foot; and of what
/// the card holds in their place while it has none.
nonisolated struct RailRun<ID: Hashable> {
    var card: UUID?
    var head: CGFloat = 0
    var rows: [(id: ID, height: CGFloat)]
    var empty: CGFloat = 0
    var foot: CGFloat = 0
}

/// Rows' heights by id, and the cards' heads' by their card's, in a box, so writing one doesn't
/// redraw the rail.
final nonisolated class RowHeights<ID: Hashable> {
    var byID: [ID: CGFloat] = [:]
    var heads: [UUID: CGFloat] = [:]
    /// What each card holds while it has no row, its frame in the rail's space.
    var empties: [UUID: CGRect] = [:]
    /// Each row's frame, and the end view's, in the rail's space.
    var frames: [ID: CGRect] = [:]
    var end: CGRect = .zero
}

nonisolated extension RailDrag {
    /// The candidates at each boundary between the rows other than the lifted one, top to
    /// bottom: a gap opens above each row in turn, and after the last. Between plain rows, or two
    /// rows of one group, there is one; at a group's edge, one inside the group and one outside,
    /// and between two groups, one inside each and one between. `groups` names each grouped row's
    /// group, as `groups(_:joined:)` gives it.
    ///
    /// Each card has its own, as if it were a rail of its own, so the end of one and the start of
    /// the next, above the same row, are two, a head and a foot apart; an empty one has one, in
    /// the place of what it holds, which the lifted row's own card holds too once it is away.
    static func candidates<ID: Hashable>(
        runs: [RailRun<ID>],
        lifted: ID,
        groups: [ID: Int] = [:],
    ) -> [Candidate<ID>] {
        var top: CGFloat = 0
        var candidates: [Candidate<ID>] = []
        for (index, run) in runs.enumerated() {
            top += run.head
            var above: ID?
            func boundary(_ place: RailSlot<ID>.Place, below: ID?) {
                let (upper, lower) = (above.flatMap { groups[$0] }, below.flatMap { groups[$0] })
                let joins: [RailNeighbor?] = if let upper, upper == lower {
                    [.above]
                } else {
                    (upper == nil ? [] : [.above]) + [nil] + (lower == nil ? [] : [.below])
                }
                candidates += joins.map {
                    let slot = RailSlot(place, joining: $0, card: run.card)
                    return Candidate(slot: slot, gapTop: top)
                }
            }
            for row in run.rows where row.id != lifted {
                boundary(.before(row.id), below: row.id)
                top += row.height
                above = row.id
            }
            let next = runs.dropFirst(index + 1).lazy.flatMap(\.rows).first { $0.id != lifted }
            boundary(next.map { .before($0.id) } ?? .end, below: nil)
            top += (above == nil ? run.empty : 0) + run.foot
        }
        return candidates
    }

    /// The candidates among `rows` in no card, stacked from 0.
    static func candidates<ID: Hashable>(
        rows: [(id: ID, height: CGFloat)],
        lifted: ID,
        groups: [ID: Int] = [:],
    ) -> [Candidate<ID>] {
        candidates(runs: [RailRun(rows: rows)], lifted: lifted, groups: groups)
    }

    /// Each row's top, the runs stacked from 0.
    static func tops<ID: Hashable>(_ runs: [RailRun<ID>]) -> [ID: CGFloat] {
        var tops: [ID: CGFloat] = [:]
        var top: CGFloat = 0
        for run in runs {
            top += run.head
            for row in run.rows {
                tops[row.id] = top
                top += row.height
            }
            top += (run.rows.isEmpty ? run.empty : 0) + run.foot
        }
        return tops
    }

    /// `cards` as they show while `lifted` is held over `slot`: it leaves its card for the slot's.
    static func cards<ID: Hashable>(
        _ cards: [RailCard<ID>],
        moving lifted: ID,
        to slot: RailSlot<ID>,
    ) -> [RailCard<ID>] {
        guard cards.contains(where: { $0.id == slot.card }) else { return cards }
        return cards.map { card in
            var card = card
            card.rows.removeAll { $0 == lifted }
            if card.id == slot.card {
                card.rows.insert(lifted, at: index(of: slot.place, in: card.rows))
            }
            return card
        }
    }
}

/// Each row's node's center on a rail, by the row's id.
struct RowNodes: PreferenceKey {
    static let defaultValue: [AnyHashable: Anchor<CGPoint>] = [:]

    static func reduce(
        value: inout [AnyHashable: Anchor<CGPoint>],
        nextValue: () -> [AnyHashable: Anchor<CGPoint>],
    ) {
        value.merge(nextValue()) { first, _ in first }
    }
}

/// Where each row's node is from the row's top leading corner, by the row's id.
struct RowNodeInsets: PreferenceKey {
    static let defaultValue: [AnyHashable: CGPoint] = [:]

    static func reduce(
        value: inout [AnyHashable: CGPoint],
        nextValue: () -> [AnyHashable: CGPoint],
    ) {
        value.merge(nextValue()) { first, _ in first }
    }
}

/// Every node's center in a view, in order: on a rail, the rows', which place the regroup field,
/// and each row's own, read by id (`RowNodes`); on a card, its own.
struct RailNodes: PreferenceKey {
    static let defaultValue: [Anchor<CGPoint>] = []

    static func reduce(value: inout [Anchor<CGPoint>], nextValue: () -> [Anchor<CGPoint>]) {
        value += nextValue()
    }
}
