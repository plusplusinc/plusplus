import SwiftUI

/// Where a row dragged on a rail lands. A slot names a row by id, not an index, so it still means
/// the same place if the rows change under it.
public nonisolated struct RailSlot<ID: Hashable>: Hashable {
    public enum Place: Hashable {
        /// Just above this row.
        case before(ID)
        /// After the last row.
        case end
    }

    public var place: Place
    /// The neighbor whose group the row joins there, or nil to land on its own. Between two rows
    /// of one group a row always joins it.
    public var joining: RailNeighbor?
    /// The card it is in, on a rail with cards: the end of one and the start of the next are
    /// above the same row.
    public var card: UUID?

    public init(_ place: Place, joining: RailNeighbor? = nil, card: UUID? = nil) {
        self.place = place
        self.joining = joining
        self.card = card
    }

    /// Just above `id`.
    public static func before(
        _ id: ID,
        joining: RailNeighbor? = nil,
        card: UUID? = nil,
    ) -> Self {
        Self(.before(id), joining: joining, card: card)
    }

    /// Whether `other` is in the same place, whatever each joins there: they share a gap.
    func isSamePlace(as other: Self) -> Bool {
        place == other.place && card == other.card
    }

    /// The same place, joining `neighbor` there, or nothing.
    func joining(_ neighbor: RailNeighbor?) -> Self {
        Self(place, joining: neighbor, card: card)
    }

    /// After the last row.
    public static var end: Self {
        Self(.end)
    }
}

extension RailSlot: Sendable where ID: Sendable { }
extension RailSlot.Place: Sendable where ID: Sendable { }

/// The row next to a slot: the one above it, or below.
public nonisolated enum RailNeighbor: Hashable, Sendable {
    case above
    case below
}

/// Whether a rail has a row in the finger, lifted or held by its node, until it is let go
/// (`RailDrag.isHolding`), or its menu open (`RailMenuDrag`): a screen that moves its list on by
/// itself waits while it does.
public struct RailHolding: PreferenceKey {
    public static let defaultValue = false

    public static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

/// A row held and dragged along its rail: the timings and sizes of the lift, the gap, and the
/// drop, and the pure arithmetic of where the gap goes, so it is tested without a touch.
///
/// The drag never works in indices. It hit-tests the card against candidates, one per slot the
/// lifted row could take, each at the y in the rail where its gap would open.
nonisolated enum RailDrag {
    /// Whether a row is in the finger (`RailHolding`): lifted and not yet let go, or its node
    /// held, its row still one the rail `has`. Read from the state rather than told at each end,
    /// so a hold that ends any way at all, a drop, a cancel, the app leaving the front
    /// (`Rail.letGo(goingBack:)`), its row removed, or the rail torn down, lets go, even on the
    /// pass before the rail forgets a removed row.
    @MainActor static func isHolding<ID: Hashable>(
        drag: RailDragState<ID>?,
        regrouping: RailRegroupState<ID>?,
        has: (ID) -> Bool,
    ) -> Bool {
        if let drag, !drag.isReleased, has(drag.lifted) {
            return true
        }
        return regrouping.map { has($0.held) } ?? false
    }

    /// A step of the drag, as the gesture reports it.
    enum Phase {
        case began
        case changed
        case ended
        case cancelled
    }

    /// Where the held finger is: its y in the rail's space, and in the scroll view's.
    struct Finger {
        var inRail: CGFloat
        var inScrollView: CGFloat
        /// In the rail column, on the node, rather than on the row's content.
        var inColumn = false
    }

    /// The rail's coordinate space, in which the gesture reports where the finger is.
    static let space = "rail"

    /// How long a press holds still before the row lifts: quicker than a context menu, so the
    /// thumb doesn't tire, and long enough that a slow scroll has moved off first.
    static let hold: TimeInterval = 0.4
    /// How far a press may move before the hold fires. Further, and it is a scroll.
    static let allowableMovement: CGFloat = 10

    /// The blur of the card's shadow: soft and centered, with no offset, so it reads as lifted
    /// without moving the card off the rail.
    static let liftedShadow: CGFloat = 8
    /// How far from where it settles a card let go starts to fade, so it stays opaque while it
    /// crosses another row's text: within it, the card is nearly over its own gap.
    static let settleReach: CGFloat = 16

    /// How opaque a card's fill and shadow are, `lifted` risen (0 to 1) with its top at `top`:
    /// let go, settling to `rest`, it stays opaque until within `settleReach` of it.
    static func cardOpacity(lifted: Double, top: CGFloat, rest: CGFloat?) -> Double {
        let away = rest.map { min(abs(top - $0) / settleReach, 1) } ?? 0
        return max(lifted, away)
    }

    /// How far past a switch point the card must go to leave the slot it is in, so the gap
    /// doesn't flap, and tick, at the boundary.
    static let deadBand: CGFloat = 4

    /// How deep the band at each end of the visible area is where a held row scrolls the list.
    static let edgeZone: CGFloat = 64
    /// How fast the list scrolls with the finger at the very edge, in points a second.
    static let edgeTopSpeed: CGFloat = 900

    /// How far past a group's edge the card must go to switch between the slot inside the group
    /// and the one outside it, either way, so a member lifted to look at it, or a wobble near the
    /// edge, doesn't leave the group, and a row joins one only on a deliberate move.
    static let edgeSlotSpread: CGFloat = 24

    /// A place the lifted row could land, and the top of its gap in the rail's space. At a
    /// group's edge, the slots inside and outside the group share a gap.
    struct Candidate<ID: Hashable>: Equatable {
        var slot: RailSlot<ID>
        var gapTop: CGFloat
    }

    /// The slot the lifted row was lifted from, where dropping it changes nothing: its own place,
    /// in its own `card`, if the rail has any, and its own group, or none.
    static func origin<ID: Hashable>(
        of lifted: ID,
        in ids: [ID],
        card: UUID? = nil,
        candidates: [Candidate<ID>],
        groups: [ID: Int],
    ) -> RailSlot<ID>? {
        guard let index = ids.firstIndex(of: lifted) else { return nil }
        let place: RailSlot<ID>.Place = index + 1 < ids.count ? .before(ids[index + 1]) : .end
        let rest = ids.filter { $0 != lifted }
        return candidates.first { candidate in
            candidate.slot.place == place && candidate.slot.card == card
                && group(joinedAt: candidate.slot, in: rest, groups: groups) == groups[lifted]
        }?.slot
    }

    /// The group a row dropped at `slot` among `rest` joins, or nil for none: `newGroup` when it
    /// pairs with a plain row.
    static func group<ID: Hashable>(
        joinedAt slot: RailSlot<ID>,
        in rest: [ID],
        groups: [ID: Int],
    ) -> Int? {
        guard let neighbor = neighbor(joinedAt: slot, in: rest, groups: groups) else { return nil }
        return groups[neighbor] ?? newGroup
    }

    /// The row a row dropped at `slot` among `rest` joins: the neighbor the slot names, or,
    /// between two rows of one group, the one above. Nil for none.
    static func neighbor<ID: Hashable>(
        joinedAt slot: RailSlot<ID>,
        in rest: [ID],
        groups: [ID: Int],
    ) -> ID? {
        let index = index(of: slot.place, in: rest)
        let above = index > 0 ? rest[index - 1] : nil
        let below = index < rest.count ? rest[index] : nil
        switch slot.joining {
        case .above: return above
        case .below: return below
        case nil:
            guard let above, let below, let group = groups[above], groups[below] == group
            else { return nil }
            return above
        }
    }

    /// Where a row at `place` goes among `rest`: before the row it names, or at the end.
    static func index<ID: Hashable>(of place: RailSlot<ID>.Place, in rest: [ID]) -> Int {
        switch place {
        case let .before(id): rest.firstIndex(of: id) ?? rest.endIndex
        case .end: rest.endIndex
        }
    }

    /// Each grouped row's group, numbered by where it starts in `ids`: a row joined to the next,
    /// as `joined` has it, is in a group with it.
    static func groups<ID: Hashable>(_ ids: [ID], joined: Set<ID>) -> [ID: Int] {
        var groups: [ID: Int] = [:]
        var start: Int?
        for (index, id) in ids.enumerated() {
            let fromAbove = index > 0 && joined.contains(ids[index - 1])
            let toBelow = index + 1 < ids.count && joined.contains(id)
            if !fromAbove {
                start = toBelow ? index : nil
            }
            if let start {
                groups[id] = start
            }
        }
        return groups
    }

    /// The rows joined to the next in `ids`, by `groups`: each row whose next row is in its group.
    static func joined<ID: Hashable>(_ ids: [ID], groups: [ID: Int]) -> Set<ID> {
        Set(zip(ids, ids.dropFirst()).compactMap { row, next in
            groups[row] != nil && groups[row] == groups[next] ? row : nil
        })
    }

    /// The rows joined to the next while `lifted` is held over `slot`: as at rest, the lifted row
    /// out of its own group and in the one the slot joins.
    static func joined<ID: Hashable>(
        _ ids: [ID],
        joined: Set<ID>,
        moving lifted: ID,
        to slot: RailSlot<ID>,
    ) -> Set<ID> {
        var groups = groups(ids, joined: joined)
        let rest = ids.filter { $0 != lifted }
        let neighbor = neighbor(joinedAt: slot, in: rest, groups: groups)
        groups[lifted] = neighbor.map { groups[$0] ?? newGroup }
        if let neighbor {
            groups[neighbor] = groups[lifted]
        }
        return Self.joined(order(ids, moving: lifted, to: slot), groups: groups)
    }

    /// The row the finger is over, from `rows`' heights stacked from `top`: the first above them
    /// and the last below them. Leaving `current` takes `deadBand` past its edge.
    static func reach<ID: Hashable>(
        fingerY: CGFloat,
        rows: [(id: ID, height: CGFloat)],
        from top: CGFloat = 0,
        current: ID?,
    ) -> ID? {
        // Each row's top, and the bottom of the last.
        let edges = rows.reduce(into: [top]) { edges, row in
            edges.append((edges.last ?? top) + row.height)
        }
        if let held = rows.firstIndex(where: { $0.id == current }),
           fingerY >= edges[held] - deadBand, fingerY < edges[held + 1] + deadBand
        {
            return rows[held].id
        }
        let under = rows.indices.first { fingerY < edges[$0 + 1] } ?? rows.indices.last
        return under.map { rows[$0].id }
    }

    /// The slot whose gap is nearest the card's top. The gap moves past a row once the card has
    /// traveled half that row's height, the same felt point for one line, two, or the largest
    /// text, and leaving `current` takes `deadBand` more. At a group's edge, where the slots
    /// inside and outside share a gap, the card switches between them at the gap's top, but
    /// leaving `current` there takes `edgeSlotSpread` more: a member lifted from its group's edge
    /// stays in it until the card goes that far out, and a row comes in from outside only as far
    /// past the edge.
    static func candidate<ID: Hashable>(
        for cardTop: CGFloat,
        in candidates: [Candidate<ID>],
        current: RailSlot<ID>?,
    ) -> RailSlot<ID> {
        guard !candidates.isEmpty else { return .end }
        let lines = candidates.indices.dropLast().map { switchLine(after: $0, in: candidates) }
        let nearest = lines.firstIndex { cardTop < $0.y } ?? candidates.count - 1
        guard let current, var index = candidates.firstIndex(where: { $0.slot == current })
        else { return candidates[nearest].slot }
        // Step toward the nearest across each line the card is far enough past.
        while index < nearest, cardTop >= lines[index].y + lines[index].margin {
            index += 1
        }
        while index > nearest, cardTop <= lines[index - 1].y - lines[index - 1].margin {
            index -= 1
        }
        return candidates[index].slot
    }

    /// Where the card's top switches from `candidates[index]` to the next, and how far past it
    /// the card must go to leave the one it is in. Between boundaries, halfway between their
    /// gaps. At one boundary, at its gap: between two groups, where a plain slot sits between the
    /// slots inside each, `deadBand` either side of it, so the plain slot can be reached.
    private static func switchLine<ID: Hashable>(
        after index: Int,
        in candidates: [Candidate<ID>],
    ) -> (y: CGFloat, margin: CGFloat) {
        let (upper, lower) = (candidates[index], candidates[index + 1])
        guard upper.slot.isSamePlace(as: lower.slot) else {
            return ((upper.gapTop + lower.gapTop) / 2, deadBand)
        }
        let isBetweenGroups = candidates.count { $0.slot.isSamePlace(as: upper.slot) } > 2
        let offset = isBetweenGroups ? (lower.slot.joining == .below ? deadBand : -deadBand) : 0
        return (upper.gapTop + offset, edgeSlotSpread)
    }

    /// `ids` as they show while `lifted` is held over `slot`: the lifted row in the gap.
    static func order<ID: Hashable>(_ ids: [ID], moving lifted: ID, to slot: RailSlot<ID>) -> [ID] {
        guard ids.contains(lifted) else { return ids }
        var order = ids.filter { $0 != lifted }
        order.insert(lifted, at: index(of: slot.place, in: order))
        return order
    }

    /// How far the held finger must go toward an edge, since the lift, before that edge's band
    /// scrolls the list: as far as turns a press into a scroll, or, lifted nearer the edge than
    /// that, to the edge, so the band arms without the finger going over a bar.
    static let edgeArming: CGFloat = 10

    /// Where the held finger has been since the row lifted. An edge's band scrolls the list only
    /// once the finger has gone `edgeArming` toward that edge, so a row lifted in a band and held
    /// still stays put, and lands where it was.
    struct Travel {
        let start: CGFloat
        private(set) var span: ClosedRange<CGFloat>

        init(from y: CGFloat) {
            start = y
            span = y ... y
        }

        mutating func pass(_ y: CGFloat) {
            span = min(span.lowerBound, y) ... max(span.upperBound, y)
        }

        /// Whether the finger has gone far enough toward the edge at `top`, at least a point.
        func hasGoneUp(toward top: CGFloat) -> Bool {
            start - span.lowerBound >= min(edgeArming, max(start - top, 1))
        }

        /// Whether the finger has gone far enough toward the edge at `bottom`, at least a point.
        func hasGoneDown(toward bottom: CGFloat) -> Bool {
            span.upperBound - start >= min(edgeArming, max(bottom - start, 1))
        }
    }

    /// How fast to scroll, in points a second, with the finger at `fingerY` in a visible area
    /// spanning `visible`: nothing outside the bands at its ends, or in a band the finger hasn't
    /// gone toward since the lift, then rising as the square of how deep the finger is in one,
    /// slow near its inner line for precision and fast at the edge to cross a long list. Up is
    /// negative. A finger past the edge counts as at it.
    static func edgeSpeed(
        fingerY: CGFloat,
        visible: ClosedRange<CGFloat>,
        travel: Travel,
    ) -> CGFloat {
        let zone = min(edgeZone, (visible.upperBound - visible.lowerBound) / 2)
        guard zone > 0 else { return 0 }
        let intoTop = (visible.lowerBound + zone - fingerY) / zone
        let intoBottom = (fingerY - (visible.upperBound - zone)) / zone
        if intoTop > 0 {
            guard travel.hasGoneUp(toward: visible.lowerBound) else { return 0 }
            return -edgeTopSpeed * pow(min(intoTop, 1), 2)
        }
        if intoBottom > 0 {
            guard travel.hasGoneDown(toward: visible.upperBound) else { return 0 }
            return edgeTopSpeed * pow(min(intoBottom, 1), 2)
        }
        return 0
    }
}
