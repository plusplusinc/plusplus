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
    /// How far from the middle of an empty card's + the line stops, above it and below, at the
    /// default text size: a little clear of its arms.
    static let lineBreak: CGFloat = 12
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
        /// A head, whether its card is the rail's first; a foot, whether its card shows what an
        /// empty one holds.
        let isFirst: Bool
        let showsEmpty: Bool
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

    /// How `id`'s row sits in its card.
    func inCard(_ id: RowID) -> RowInCard {
        RowInCard(inset: rowInset, isSwiped: swiped.contains(id))
    }

    /// The cards as they show: with a row held, as they would be if it were dropped now.
    var shownCards: [RailCard<RowID>] {
        guard let drag else { return cards }
        return RailDrag.cards(cards, moving: drag.lifted, to: drag.shownSlot)
    }

    /// The cards left out with `hidesEmpty`: those with no row but one still arriving. One a drop
    /// empties goes only once the held row has landed (`hiddenAtDrop`): in the drop's own
    /// transaction it would move the rows the held one is settling among.
    var hiddenCards: Set<UUID> {
        guard cardViews.hidesEmpty else { return [] }
        return hiddenAtDrop ?? Set(cards.filter { isEmpty($0) }.map(\.id))
    }

    /// Whether `card` has no row, or only one still arriving, which takes no room yet.
    func isEmpty(_ card: RailCard<RowID>) -> Bool {
        card.rows.allSatisfy { $0 == arriving }
    }

    /// The stack's views, top to bottom, `rows` being the rows as they show. A card whose only row
    /// is held elsewhere shows as empty, and an empty one with the gap in it doesn't: the gap and
    /// what an empty card holds trade places, so nothing below them moves, then or at the drop.
    func pieces(_ rows: [Data.Element]) -> [RailPiece<Data.Element>] {
        guard !cards.isEmpty else { return rows.map(RailPiece.row) }
        let byID = Dictionary(rows.map { ($0.id, $0) }) { first, _ in first }
        let hidden = hiddenCards
        let onLine = rows.count { $0.id != arriving }
        var passed = 0
        var isFirst = true
        return shownCards.flatMap { card -> [RailPiece<Data.Element>] in
            let showsEmpty = !cardViews.hidesEmpty && isEmpty(card)
            func edge() -> RailPiece<Data.Element>.Edge {
                .init(
                    card: card.id,
                    isOnLine: passed > 0 && passed < onLine,
                    isFirst: isFirst,
                    showsEmpty: showsEmpty,
                )
            }
            let head = edge()
            passed += card.rows.count { $0 != arriving }
            let inCard = card.rows.compactMap { byID[$0] }.map(RailPiece.row)
            guard !hidden.contains(card.id) else { return inCard }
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
        let hidden = hiddenCards
        return cards.filter { !hidden.contains($0.id) }.map { card in
            RailRun(
                card: card.id,
                head: heights.heads[card.id] ?? 0,
                rows: measured(card.rows),
                empty: cardViews.hidesEmpty ? 0 : heights.empties[card.id]?.height ?? 0,
                foot: RailCardMetrics.bottom,
            )
        }
    }

    // MARK: - What is drawn

    /// The top of a card: the gap over it, then the head given for it.
    func cardHead(
        _ edge: RailPiece<Data.Element>.Edge,
        drawsLine: Bool,
        shift: CGFloat,
    ) -> some View {
        cardViews.head(edge.card)
            .environment(\.railPlace.inset, rowInset)
            .padding(.horizontal, rowInset)
            .frame(maxWidth: .infinity, alignment: .leading)
            .anchorPreference(key: CardEdges.self, value: .bounds) {
                [edge.card: CardEdges.Ends(head: $0)]
            }
            .padding(.top, edge.isFirst ? 0 : RailCardMetrics.gap)
            .background(alignment: .topLeading) { stretch(edge, isDrawn: drawsLine) }
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                heights.heads[edge.card] = height
                noteRemeasured()
            }
            .offset(y: shift)
            .transition(RailCardFade(rise: heights.heads[edge.card] ?? 0))
    }

    /// The bottom of a card: in an empty one what is given for it, then the card's own room. What
    /// is given is always there, unseen, so its height is known before it shows.
    func cardFoot(
        _ edge: RailPiece<Data.Element>.Edge,
        drawsLine: Bool,
        shift: CGFloat,
    ) -> some View {
        CardFootLayout(openness: edge.showsEmpty ? 1 : 0) {
            cardViews.empty(edge.card)
                .environment(\.railPlace.inset, rowInset)
                .padding(.horizontal, rowInset)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(alignment: .topLeading) { lineBreak(isShown: edge.isOnLine) }
                .reportingFrame { frame in
                    let isResized = heights.empties[edge.card]?.height != frame.height
                    heights.empties[edge.card] = frame
                    if isResized {
                        noteRemeasured()
                    }
                }
                .animation(emptyFade(isComing: edge.showsEmpty)) {
                    $0.opacity(edge.showsEmpty ? 1 : 0)
                }
                .allowsHitTesting(edge.showsEmpty)
                .accessibilityShown(edge.showsEmpty)
                // It still moves with its card as it goes: at once, as the room closes, it was
                // over the card's name for a frame.
                .transaction(value: edge.showsEmpty) {
                    $0.animation = $0.aroundFoot ?? $0.animation
                }
        }
        // Closing as an added row's own place opens; else at once, a held row's gap having traded
        // places with it.
        .transaction(value: edge.showsEmpty) {
            $0.aroundFoot = $0.isRailEntry ? nil : $0.animation
            $0.animation = $0.isRailEntry ? RailEntry.space(reduceMotion: reduceMotion) : nil
        }
        .anchorPreference(key: CardEdges.self, value: .bounds) {
            [edge.card: CardEdges.Ends(foot: $0)]
        }
        .background(alignment: .topLeading) { stretch(edge, isFoot: true, isDrawn: drawsLine) }
        .offset(y: shift)
        .transition(RailCardFade())
    }

    /// What an empty card holds comes once a row removed from there has faded: together, their
    /// words print over each other. A held row's gap is bare, so there it keeps up with the finger.
    private func emptyFade(isComing: Bool) -> Animation? {
        if reduceMotion { return nil }
        return isComing && drag == nil ? .fadeAfterOut : .nudge
    }

    /// How far down an empty card's row the line breaks around its +, which sits where a row's
    /// node would.
    private var lineBreakSpan: ClosedRange<CGFloat>? {
        railNode.map { node in
            let reach = RailCardMetrics.lineBreak * pen.scale
            return node.y - reach ... node.y + reach
        }
    }

    /// The card's own ground over the line, around the + of what an empty card holds, so the line
    /// stops above it and starts again below it. Over it, rather than a line with a hole, so it
    /// comes and goes with the +, whichever drawing of the line is under it.
    @ViewBuilder
    private func lineBreak(isShown: Bool) -> some View {
        if isShown, let span = lineBreakSpan {
            RailStretch(isBreak: true)
                .frame(height: span.upperBound - span.lowerBound)
                .padding(.leading, rowInset)
                .offset(y: span.lowerBound)
        }
    }

    /// The same breaks in the rail's space, which a held card keeps clear in the line it draws
    /// over its shadow.
    var lineBreaks: [CGRect] {
        guard let span = lineBreakSpan, drag != nil else { return [] }
        return pieces(shownRows).compactMap { piece in
            guard case let .foot(edge) = piece, edge.showsEmpty, edge.isOnLine,
                  let frame = heights.empties[edge.card] else { return nil }
            return CGRect(
                x: frame.minX,
                y: frame.minY + span.lowerBound,
                width: frame.width,
                height: span.upperBound - span.lowerBound,
            )
        }
    }

    /// The line's stretch through a card's end, as each row draws its own, gone at once while the
    /// rail draws the line (`RailPlace.drawsOwnLine`).
    /// A foot under a row is a few points of it, in whole as the head under it starts: run on in
    /// step, the two left a gap between them.
    private func stretch(
        _ edge: RailPiece<Data.Element>.Edge,
        isFoot: Bool = false,
        isDrawn: Bool,
    ) -> some View {
        RailStretch()
            .padding(.leading, rowInset)
            .scaleEffect(y: edge.isOnLine ? 1 : 0, anchor: .top)
            .transaction(value: edge.isOnLine) { transaction in
                if transaction.isRailEntry {
                    transaction.animation = isFoot && !edge.showsEmpty
                        ? RailEntry.intoCards(reduceMotion: reduceMotion)
                        : RailEntry.acrossCards(reduceMotion: reduceMotion)
                }
            }
            .opacity(isDrawn ? 1 : 0)
            .transaction(value: isDrawn) { $0.animation = nil }
    }

    /// Every card's ground, behind all else on the rail, each from its head's top to its foot's
    /// bottom. One drawing for a card, always, rather than a slice behind each of its views: a
    /// slice fades with a row that goes, which would show the screen through the card, and the
    /// wells and the line drawn once under the rows would be under it. It moves on the views' own
    /// transaction, as the line drawn once does (`RailDrawing`), and opens and closes on it too
    /// (`RailGround`).
    func grounds(_ edges: [UUID: CardEdges.Ends], in proxy: GeometryProxy) -> some View {
        ForEach(shownCards) { card in
            if let ends = edges[card.id], let head = ends.head, let foot = ends.foot {
                Color.clear
                    .transition(RailGround(head: proxy[head], foot: proxy[foot]))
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

/// The line down the whole height it is given, at the nodes' place across a row; or a break in it,
/// in a card's ground, a point wider either side so no edge of the line shows.
private struct RailStretch: View {
    var isBreak = false
    @ScaledMetric(relativeTo: .body) private var lineWidth = railLineWidth

    var body: some View {
        GeometryReader { proxy in
            RailNodeColumn {
                Rectangle()
                    .fill(.pp(isBreak ? .surface : .rail))
                    .frame(width: lineWidth + (isBreak ? 2 : 0), height: proxy.size.height)
            }
            .frame(height: proxy.size.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A row `inset` from its card's sides, shown no further than them while it is swiped open, when it
/// slides past them. Only then: cut to its card at rest, every row was drawn through a mask, which
/// doubled what each frame of a move cost to draw. With no inset there is no card, and it shows
/// everywhere.
struct RowInCard: ViewModifier {
    let inset: CGFloat
    let isSwiped: Bool

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, inset)
            .clipShape(CardSides(isInCard: inset > 0 && isSwiped))
    }
}

/// Between a card's sides, above and below without end, as a row's strokes reach its neighbors.
private nonisolated struct CardSides: Shape {
    let isInCard: Bool

    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: isInCard ? 0 : -10000, dy: -10000))
    }
}

/// From `top` to `bottom`, across its frame.
nonisolated struct GroundShape: Shape {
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

/// Each card's head and foot, by its id.
struct CardEdges: PreferenceKey {
    struct Ends {
        var head: Anchor<CGRect>?
        var foot: Anchor<CGRect>?
    }

    static let defaultValue: [UUID: Ends] = [:]

    static func reduce(value: inout [UUID: Ends], nextValue: () -> [UUID: Ends]) {
        value.merge(nextValue()) { one, other in
            Ends(head: one.head ?? other.head, foot: one.foot ?? other.foot)
        }
    }
}
