import SwiftUI

// A rail's rows in cards: each card a `surface` ground under a head, its rows, and a foot, all of
// them in the rail's one stack, so the one line runs on through every card and the gaps between.

/// The room a card on a rail keeps around what is in it.
nonisolated enum RailCardMetrics {
    /// Between one card and the next.
    static let gap = Spacing.md - Spacing.xs
    /// How much further in than a rail's own its rows are, either side.
    static let rowInset = Spacing.sm
    /// Under the last row, which has its own inset above this.
    static let bottom = Spacing.xs
}

/// One view in the rail's stack: a row, or a card's head or foot. One list of them rather than
/// one for each card, so a row that goes from one card to another stays the same view, its hold
/// with it.
enum RailPiece<Item: Identifiable>: Identifiable {
    /// A card's end: its head, over its rows, or its foot, under them.
    struct Edge {
        let card: UUID
        /// Whether the line runs through it: between two rows on the line.
        let isOnLine: Bool
        /// A head, whether its card is the rail's first; a foot, whether its card is empty.
        let isFirst: Bool
        let isEmpty: Bool
    }

    enum Name: Hashable {
        case row(Item.ID)
        case head(UUID)
        case foot(UUID)
    }

    case row(Item)
    case head(Edge)
    case foot(Edge)

    var id: Name {
        switch self {
        case let .row(item): .row(item.id)
        case let .head(edge): .head(edge.card)
        case let .foot(edge): .foot(edge.card)
        }
    }
}

extension Rail {
    /// How much further in the rows are, either side, than on a rail without cards.
    var rowInset: CGFloat {
        cards.isEmpty ? 0 : RailCardMetrics.rowInset
    }

    /// The cards as they show: with a row held, as they would be if it were dropped now.
    var shownCards: [RailCard<RowID>] {
        guard let drag else { return cards }
        return RailDrag.cards(cards, moving: drag.lifted, to: drag.shownSlot)
    }

    /// The cards that show as empty: those with no row but one still arriving. What a drop empties
    /// or fills shows so only once the held row has landed (`emptyAtDrop`).
    var emptyCards: Set<UUID> {
        emptyAtDrop ?? Set(cards.filter { $0.rows.allSatisfy { $0 == arriving } }.map(\.id))
    }

    /// The stack's views, top to bottom, `rows` being the rows as they show. An empty card with
    /// `hidesEmpty` shows nothing but a row arriving in it, which takes no room yet.
    func pieces(_ rows: [Data.Element]) -> [RailPiece<Data.Element>] {
        guard !cards.isEmpty else { return rows.map(RailPiece.row) }
        let byID = Dictionary(rows.map { ($0.id, $0) }) { first, _ in first }
        let empty = emptyCards
        let onLine = rows.count { $0.id != arriving }
        var passed = 0
        var isFirst = true
        return shownCards.flatMap { card -> [RailPiece<Data.Element>] in
            let isEmpty = empty.contains(card.id)
            func edge() -> RailPiece<Data.Element>.Edge {
                .init(
                    card: card.id,
                    isOnLine: passed > 0 && passed < onLine,
                    isFirst: isFirst,
                    isEmpty: isEmpty,
                )
            }
            let head = edge()
            passed += card.rows.count { $0 != arriving }
            let inCard = card.rows.compactMap { byID[$0] }.map(RailPiece.row)
            guard !(isEmpty && cardViews.hidesEmpty) else { return inCard }
            let foot = edge()
            isFirst = false
            return [.head(head)] + inCard + [.foot(foot)]
        }
    }

    /// The rows where they are at rest, in their cards.
    var restRuns: [RailRun<RowID>] {
        runs(cards, rows: data.map(\.id))
    }

    /// The rows where they show, the held one in its gap.
    var shownRuns: [RailRun<RowID>] {
        runs(shownCards, rows: shownRows.map(\.id))
    }

    /// The card `id` is in, on a rail with cards.
    func card(of id: RowID) -> RailCard<RowID>? {
        cards.first { $0.rows.contains(id) }
    }

    private func runs(_ cards: [RailCard<RowID>], rows: [RowID]) -> [RailRun<RowID>] {
        // Read so heights measured while a row is held redraw its gap and card.
        _ = remeasured
        func measured(_ ids: [RowID]) -> [(id: RowID, height: CGFloat)] {
            ids.map { ($0, heights.byID[$0] ?? 0) }
        }
        guard !cards.isEmpty else { return [RailRun(rows: measured(rows))] }
        let hidden = cardViews.hidesEmpty ? emptyCards : []
        return cards.filter { !hidden.contains($0.id) }.map { card in
            RailRun(
                card: card.id,
                head: heights.heads[card.id] ?? 0,
                rows: measured(card.rows),
                foot: heights.feet[card.id] ?? 0,
            )
        }
    }

    // MARK: - What is drawn

    /// The top of a card: the gap over it, then the head given for it.
    func cardHead(_ edge: RailPiece<Data.Element>.Edge, drawsLine: Bool) -> some View {
        cardViews.head(edge.card)
            .padding(.horizontal, rowInset)
            .frame(maxWidth: .infinity, alignment: .leading)
            .anchorPreference(key: CardEdges.self, value: .top) {
                [edge.card: CardEdges.Ends(top: $0)]
            }
            .padding(.top, edge.isFirst ? 0 : RailCardMetrics.gap)
            .background(alignment: .topLeading) { stretch(edge, isDrawn: drawsLine) }
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                heights.heads[edge.card] = height
                noteRemeasured()
            }
    }

    /// The bottom of a card: in an empty one what is given for it, then the card's own room.
    func cardFoot(_ edge: RailPiece<Data.Element>.Edge, drawsLine: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if edge.isEmpty {
                cardViews.empty(edge.card).padding(.horizontal, rowInset)
            }
            Color.clear.frame(height: RailCardMetrics.bottom)
        }
        // What an empty card holds goes with the card's bottom edge, never past it.
        .clipped()
        .anchorPreference(key: CardEdges.self, value: .bottom) {
            [edge.card: CardEdges.Ends(bottom: $0)]
        }
        .background(alignment: .topLeading) { stretch(edge, isDrawn: drawsLine) }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
            heights.feet[edge.card] = height
            noteRemeasured()
        }
    }

    /// The line's stretch through a card's end, as each row draws its own, gone at once while the
    /// rail draws the line (`RailPlace.drawsOwnLine`).
    private func stretch(_ edge: RailPiece<Data.Element>.Edge, isDrawn: Bool) -> some View {
        RailStretch()
            .padding(.leading, rowInset)
            .opacity(edge.isOnLine ? 1 : 0)
            .opacity(isDrawn ? 1 : 0)
            .transaction(value: isDrawn) { $0.animation = nil }
    }

    /// Every card's ground, behind all else on the rail, each from its head's top to its foot's
    /// bottom. One drawing for a card, always, rather than a slice behind each of its views: a
    /// slice fades with a row that goes, which would show the screen through the card, and the
    /// wells and the line drawn once under the rows would be under it. It moves on the views' own
    /// transaction, as the line drawn once does (`RailDrawing`).
    func grounds(_ edges: [UUID: CardEdges.Ends], in proxy: GeometryProxy) -> some View {
        ForEach(shownCards) { card in
            if let ends = edges[card.id], let top = ends.top, let bottom = ends.bottom {
                CardGround(top: proxy[top].y, bottom: proxy[bottom].y, radius: Radius.card)
                    .fill(.pp(.surface))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Redraws a held row's gap and card for a height measured meanwhile.
    func noteRemeasured() {
        if drag != nil || regrouping != nil {
            remeasured += 1
        }
    }
}

/// The line down the whole height it is given, at the nodes' place across a row.
private struct RailStretch: View {
    @ScaledMetric(relativeTo: .body) private var lineWidth = railLineWidth

    var body: some View {
        GeometryReader { proxy in
            RailNodeColumn {
                Rectangle()
                    .fill(.pp(.rail))
                    .frame(width: lineWidth, height: proxy.size.height)
            }
            .frame(height: proxy.size.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A row `inset` from its card's sides, shown no further than them, which a row swiped open slides
/// past. With no inset there is no card, and it shows everywhere.
struct RowInCard: ViewModifier {
    let inset: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, inset)
            .clipShape(CardSides(isInCard: inset > 0))
    }
}

/// Between a card's sides, above and below without end, as a row's strokes reach its neighbors.
private nonisolated struct CardSides: Shape {
    let isInCard: Bool

    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: isInCard ? 0 : -10000, dy: -10000))
    }
}

/// A card's ground from `top` to `bottom`, across its frame.
private nonisolated struct CardGround: Shape {
    var top: CGFloat
    var bottom: CGFloat
    let radius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(top, bottom) }
        set { (top, bottom) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: CGRect(
            x: rect.minX,
            y: rect.minY + top,
            width: rect.width,
            height: max(bottom - top, 0),
        ))
    }
}

/// Where each card starts and ends, by its id.
struct CardEdges: PreferenceKey {
    struct Ends {
        var top: Anchor<CGPoint>?
        var bottom: Anchor<CGPoint>?
    }

    static let defaultValue: [UUID: Ends] = [:]

    static func reduce(value: inout [UUID: Ends], nextValue: () -> [UUID: Ends]) {
        value.merge(nextValue()) { one, other in
            Ends(top: one.top ?? other.top, bottom: one.bottom ?? other.bottom)
        }
    }
}
