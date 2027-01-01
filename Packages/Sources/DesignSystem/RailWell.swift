import SwiftUI

// A superset's well: the area its rows sit in, flat in a card's gray, with no shadow, a step under
// the held row's. It shows only while a row or a node is held, for the superset the hold changes,
// where the thumb covers the loop: the rail draws it under its strokes (`Rail.drawnWells`,
// `Rail.spanField`). At rest a superset shows its loop alone.

/// How far in from its first row's top and its last row's bottom a well is drawn, so two
/// supersets next to each other read as two wells.
nonisolated let wellEndGap = Spacing.xxs

/// How far out from the rail's own edges a well may reach, into the screen's margin, which is
/// `Spacing.md` on every screen with a rail, keeping a little of it clear.
private nonisolated let wellReach = Spacing.md - Spacing.xs

/// How far inside a card's sides a well in it is, so the card shows all around it.
private nonisolated let wellCardInset = RailCardMetrics.rowInset + Spacing.xxs

nonisolated extension RailDrag {
    /// Where a row's node sits, which places the wells: the same on every row, so the furthest
    /// across of `insets`, each row's node in its row, a row swiped open having slid its node to
    /// the left, and the highest. Read at rest; while a row or node is held it stays `known`, as
    /// a moving row reports its node up to a row's height out, and is read only while unknown,
    /// as at a snapshot's moment.
    static func railNode(
        _ insets: some Collection<CGPoint>,
        isHeld: Bool,
        known: CGPoint?,
    ) -> CGPoint? {
        guard !isHeld || known == nil, let x = insets.map(\.x).max(), let y = insets.map(\.y).min()
        else { return known }
        let node = CGPoint(x: x, y: y)
        if let known, isSame(node.x, known.x), isSame(node.y, known.y) {
            return known
        }
        return node
    }

    /// How far down each row its node is, as `measured`, or `known` where `measured` places every
    /// node where it does. A layout pass measuring the same place again can differ from the last
    /// in its last bits, as the rows' first layout does once the scroll view around them has a
    /// height; kept, as a node kept by `railNode`, the rail's body doesn't run again for it,
    /// building every row again.
    static func nodeInsets<ID>(_ measured: [ID: CGFloat], known: [ID: CGFloat]) -> [ID: CGFloat] {
        let isSame = measured.count == known.count && measured.allSatisfy { id, inset in
            known[id].map { isSame(inset, $0) } ?? false
        }
        return isSame ? known : measured
    }

    /// Whether two measures of a place draw it in the same place, within a hundredth of a point.
    private static func isSame(_ one: CGFloat, _ other: CGFloat) -> Bool {
        abs(one - other) < 0.01
    }
}

/// The held card's ends where they are its well's: its top when it leads the superset, its
/// bottom when it ends it.
nonisolated struct WellCard {
    var top: CGFloat?
    var bottom: CGFloat?
}

/// A well's outline: its body from `top` to `bottom`, `leading` in from either side of its frame,
/// out past them where that is negative, and its corners.
nonisolated struct WellOutline: Equatable {
    var leading: CGFloat
    var topRadius: CGFloat
    var bottomRadius: CGFloat
    var top: CGFloat
    var bottom: CGFloat

    /// The well of the rows from `rows.lowerBound` to `rows.upperBound`, whose nodes are `node.x`
    /// across and `node.y` below each row's top. Its top corners are concentric with the curve at
    /// the top of the loop, which turns into the first row's node: the body's top as far above
    /// the node as its sides are out from the loop's line, `wellEndGap` below the row's top at
    /// most. Its bottom is `wellEndGap` above the last row's bottom, its corners as round as the
    /// top's.
    ///
    /// Where the held card is an end, `card`, that end is concentric with the card's corners
    /// instead (`CardFill`: centered on its node, as round as a plain row's node is far down it),
    /// as far past the card as the sides are out from it. The sides keep the loop's rule either
    /// way, so the well stays centered on the rows, and the card, as wide as the rows less its
    /// node's inset either side, sits inside it.
    init(rows: ClosedRange<CGFloat>, node: CGPoint, pen: LoopPen, card: WellCard = WellCard()) {
        let loop = pen.runX(nodeX: node.x)
        let margin = min(node.y - wellEndGap, loop + wellReach)
        leading = loop - margin
        topRadius = pen.radius + margin
        bottomRadius = topRadius
        top = rows.lowerBound + node.y - margin
        bottom = rows.upperBound - wellEndGap
        let clear = node.x - node.y - leading
        let cardRadius = node.y + clear
        if let cardTop = card.top {
            top = cardTop - clear
            topRadius = cardRadius
        }
        if let cardBottom = card.bottom {
            bottom = cardBottom + clear
            bottomRadius = cardRadius
        }
    }

    /// The well of rows in a card on the rail (`RailCard`), which has less room around them: its
    /// sides are `wellCardInset` inside the card's, which are the rail's own, or a little out from
    /// the loop where large text puts the loop nearer the edge than that, and its ends
    /// `wellEndGap` inside the rows'. Where the held card is an end, the well's is `wellEndGap`
    /// past it: as far as at its sides, it would come out under the card's bottom.
    init(inCard rows: ClosedRange<CGFloat>, node: CGPoint, pen: LoopPen, card: WellCard) {
        let loop = pen.runX(nodeX: node.x)
        leading = min(wellCardInset, loop - pen.half - wellEndGap)
        topRadius = pen.radius + loop - leading
        bottomRadius = topRadius
        top = rows.lowerBound + wellEndGap
        bottom = rows.upperBound - wellEndGap
        let cardRadius = node.y + max(node.x - node.y - leading, 0)
        if let cardTop = card.top {
            top = cardTop - wellEndGap
            topRadius = cardRadius
        }
        if let cardBottom = card.bottom {
            bottom = cardBottom + wellEndGap
            bottomRadius = cardRadius
        }
    }
}

/// A well, or a stretch of one, as `outline` draws it: a continuous rounded rectangle. Its ends
/// and their corners animate, so a well grows and shrinks as rows join and leave, and as a held
/// card comes to an end of it, or settles.
nonisolated struct WellShape: Shape {
    var outline: WellOutline

    var animatableData: AnimatablePair<
        AnimatablePair<CGFloat, CGFloat>,
        AnimatablePair<CGFloat, CGFloat>,
    > {
        get {
            AnimatablePair(
                AnimatablePair(outline.top, outline.bottom),
                AnimatablePair(outline.topRadius, outline.bottomRadius),
            )
        }
        set {
            (outline.top, outline.bottom) = (newValue.first.first, newValue.first.second)
            (outline.topRadius, outline.bottomRadius) =
                (newValue.second.first, newValue.second.second)
        }
    }

    func path(in rect: CGRect) -> Path {
        let body = CGRect(
            x: rect.minX + outline.leading,
            y: rect.minY + outline.top,
            width: max(rect.width - 2 * outline.leading, 0),
            height: max(outline.bottom - outline.top, 0),
        )
        return UnevenRoundedRectangle(
            topLeadingRadius: outline.topRadius,
            bottomLeadingRadius: outline.bottomRadius,
            bottomTrailingRadius: outline.bottomRadius,
            topTrailingRadius: outline.topRadius,
            style: .continuous,
        ).path(in: body)
    }
}

/// The well a hold shows, as `outline` places it in the rail's space, across a rail `width` wide:
/// the held row's superset's or a node's field. It fades in as the hold
/// lands, and, `isReleased`, out as the card settles, on the drop's transaction, so it is gone by
/// the time the row draws in its place again. With Reduce Motion it comes and goes at once. In a
/// card it is the screen's own color, as though cut through the card.
struct HeldWellFill: View {
    let outline: WellOutline
    let width: CGFloat
    let isInCard: Bool
    let isReleased: Bool
    @State private var isShown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `hasRisen` draws it already shown, for a preview or a snapshot of a moment of a drag.
    init(
        outline: WellOutline,
        width: CGFloat,
        isInCard: Bool = false,
        isReleased: Bool,
        hasRisen: Bool,
    ) {
        self.outline = outline
        self.width = width
        self.isInCard = isInCard
        self.isReleased = isReleased
        _isShown = State(initialValue: hasRisen)
    }

    var body: some View {
        WellShape(outline: outline)
            .fill(.pp(isInCard ? .background : .surface))
            // From the rail's top, where the outline's ys start, so it lies where they put it.
            .frame(width: width, height: max(outline.bottom, 0), alignment: .topLeading)
            .opacity(isShown && !isReleased ? 1 : 0)
            .onAppear {
                withAnimation(reduceMotion ? nil : .nudge) { isShown = true }
            }
    }
}

#Preview {
    HeldWellFill(
        // A two-row superset's well at the default text size.
        outline: WellOutline(
            rows: 0 ... 120,
            node: CGPoint(x: 28, y: 22),
            pen: LoopPen(lineWidth: railLineWidth, scale: 1, offset: 12),
        ),
        width: 360,
        isReleased: false,
        hasRisen: true,
    )
    .padding()
    .background(Color.pp(.background))
}
