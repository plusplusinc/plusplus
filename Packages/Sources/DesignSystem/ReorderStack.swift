import SwiftUI

/// Rows one under the other that a hold lifts and a drag puts in a new order, as an exercise is
/// on the workout screen, with no rail, no nodes, and nothing to pair: the same hold
/// (`RailLiftGesture`, `RailDrag.hold`), the same card (`CardFill` shaped from a plain rail row,
/// level, its soft shadow all around, rising on `RailDrag.lift`), a light impact as it lifts and
/// `RailDrag.slotChange` as the gap moves to a new slot, the rows moving aside on `RailDrag.gap`,
/// and the drop settling on `RailDrag.drop` as `onMove` takes the new order in the same
/// transaction, so no row moves. Inside a scroll view with `railAutoscroll`, a row dragged toward
/// its edges scrolls it, and one let go over a bar goes back on `RailDrag.cancel`. With Reduce
/// Motion, the card and the rows move at once; the haptics stay.
///
/// Where the gap opens is `RailDrag`'s arithmetic, with no groups.
public struct ReorderStack<Data: RandomAccessCollection, Row: View>: View
    where Data.Element: Identifiable
{
    typealias RowID = Data.Element.ID

    let data: Data
    let onMove: ([RowID]) -> Void
    let row: (Data.Element) -> Row
    /// Drawn at a moment of a drag: how far below its gap the card is, already risen.
    let momentOffset: CGFloat?

    @State private var drag: RailDragState<RowID>?
    /// The card's top, in the stack's space: its own state, so the finger moves it with no
    /// animation as the same move sends the gap on an animated one.
    @State private var cardTop: CGFloat = 0
    @State private var heights = RowHeights<RowID>()
    /// Counts heights measured while a row is held, which move its gap and card.
    @State private var remeasured = 0
    @State private var cardShape = CardShape()
    @State private var lifts = 0
    @State private var ticks = 0
    @Environment(\.railEdges) private var edges
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Rows a hold lifts and a drag moves: `onMove` is called with the rows' new order, unless a
    /// row was dropped where it started.
    public init(
        _ data: Data,
        onMove: @escaping ([Data.Element.ID]) -> Void,
        @ViewBuilder row: @escaping (Data.Element) -> Row,
    ) {
        self.init(data, drag: nil, onMove: onMove, row: row)
    }

    /// Rows at a moment of a drag, so a preview or a snapshot can draw it.
    init(
        _ data: Data,
        drag: RailDragState<RowID>?,
        cardOffset: CGFloat = 0,
        onMove: @escaping ([RowID]) -> Void = { _ in },
        @ViewBuilder row: @escaping (Data.Element) -> Row,
    ) {
        self.data = data
        self.onMove = onMove
        self.row = row
        _drag = State(initialValue: drag)
        momentOffset = drag == nil ? nil : cardOffset
    }

    public var body: some View {
        let cardY = drag.map { drag in
            momentOffset.map { gapTop(lifting: drag.lifted, at: drag.slot) + $0 } ?? cardTop
        }
        RailStack {
            ForEach(shownRows) { item in
                row(item)
                    // In the gap, the row is on the card.
                    .opacity(item.id == drag?.lifted ? 0 : 1)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                        heights.byID[item.id] = height
                        if drag != nil {
                            remeasured += 1
                        }
                    }
                    .liftable(isEnabled: true, columnWidth: 0, allowsColumn: false) {
                        dragged(item.id, $0, at: $1)
                    }
            }
        }
        .overlay(alignment: .top) {
            if let drag, let cardY {
                card(drag, at: cardY)
            }
        }
        .coordinateSpace(.named(RailDrag.space))
        // Measured here, where nothing moves: measured on the card, a plain row's node read
        // from where the card was drawn mid-move, and the card's corners grew as it moved.
        .background(alignment: .topLeading) { PlainRowNode(y: $cardShape.plainNodeY) }
        .background(alignment: .topLeading) {
            RailNodeColumn()
                .fixedSize()
                .hidden()
                .onGeometryChange(for: CGFloat.self, of: \.size.width) {
                    cardShape.columnWidth = $0
                }
        }
        // Torn down mid-hold, the list stops scrolling for it.
        .onDisappear {
            if drag != nil {
                edges?.letGo()
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: lifts)
        .sensoryFeedback(RailDrag.slotChange, trigger: ticks)
    }

    /// The rows in the order they show: with a row held, the order a drop now would make.
    private var shownRows: [Data.Element] {
        guard let drag else { return Array(data) }
        let byID = Dictionary(data.map { ($0.id, $0) }) { first, _ in first }
        return RailDrag.order(data.map(\.id), moving: drag.lifted, to: drag.shownSlot)
            .compactMap { byID[$0] }
    }

    private func candidates(lifting lifted: RowID) -> [RailDrag.Candidate<RowID>] {
        // Read so heights measured while a row is held redraw its gap and card.
        _ = remeasured
        return RailDrag.candidates(
            rows: data.map { ($0.id, heights.byID[$0.id] ?? 0) },
            lifted: lifted,
        )
    }

    private func gapTop(lifting lifted: RowID, at slot: RailSlot<RowID>) -> CGFloat {
        candidates(lifting: lifted).first { $0.slot.place == slot.place }?.gapTop ?? 0
    }

    private func dragged(_ id: RowID, _ phase: RailDrag.Phase, at finger: RailDrag.Finger) {
        switch phase {
        case .began:
            guard drag == nil else { return }
            let candidates = candidates(lifting: id)
            guard let origin = RailDrag.origin(
                      of: id,
                      in: data.map(\.id),
                      candidates: candidates,
                      groups: [:],
                  ),
                  let own = candidates.first(where: { $0.slot == origin })
            else { return }
            cardTop = own.gapTop
            drag = RailDragState(
                lifted: id,
                origin: origin,
                slot: origin,
                grab: finger.inRail - own.gapTop,
            )
            lifts += 1
            edges?.lift(at: finger.inScrollView) { distance, byEdge in
                cardTop += distance
                if byEdge {
                    follow(id)
                }
            }
        case .changed:
            guard let held = drag, held.lifted == id, !held.isReleased else { return }
            cardTop = finger.inRail - held.grab
            edges?.move(to: finger.inScrollView)
            let overBar = edges?.isOutside(finger.inScrollView) == true
            if overBar != held.isOverBar {
                withAnimation(reduceMotion ? nil : RailDrag.gap) { drag?.isOverBar = overBar }
            }
            follow(id)
        case .ended, .cancelled:
            guard let released = drag, released.lifted == id, !released.isReleased else { return }
            edges?.letGo()
            let goesBack = phase == .cancelled || edges?.isOutside(finger.inScrollView) == true
            settle(released, goingBack: goesBack)
        }
    }

    /// Moves the gap to the slot nearest the card, with a tick, unless over a bar, where the rows
    /// show the row back where it started.
    private func follow(_ id: RowID) {
        guard let held = drag, held.lifted == id, !held.isReleased else { return }
        let slot = RailDrag.candidate(for: cardTop, in: candidates(lifting: id), current: held.slot)
        guard slot != held.slot else { return }
        withAnimation(reduceMotion ? nil : RailDrag.gap) { drag?.slot = slot }
        if !held.isOverBar {
            ticks += 1
        }
    }

    /// Lets the held row go, into its gap or, `goingBack`, where it started: the card lowers into
    /// the gap as `onMove` reorders the data to the rows shown, in one transaction. A drop plays
    /// no haptic, as on a rail.
    private func settle(_ released: RailDragState<RowID>, goingBack: Bool) {
        let slot = goingBack ? released.origin : released.slot
        var settling = released
        settling.slot = slot
        settling.isReleased = true
        settling.isOverBar = false
        withAnimation(reduceMotion ? nil : goingBack ? RailDrag.cancel : RailDrag.drop) {
            if slot != released.origin {
                onMove(RailDrag.order(data.map(\.id), moving: released.lifted, to: slot))
            }
            cardTop = gapTop(lifting: released.lifted, at: slot)
            drag = settling
        } completion: {
            if drag?.lifted == released.lifted {
                drag = nil
            }
        }
    }

    @ViewBuilder
    private func card(_ drag: RailDragState<RowID>, at y: CGFloat) -> some View {
        if let item = data.first(where: { $0.id == drag.lifted }) {
            row(item)
                .environment(\.isOnCard, true)
                // As tall as in the rows, not as tall as the stack it is over.
                .fixedSize(horizontal: false, vertical: true)
                .modifier(PlainCardLook(
                    isReleased: drag.isReleased,
                    hasRisen: momentOffset != nil,
                    top: y,
                    shape: cardShape,
                ))
                .offset(y: y)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

extension EnvironmentValues {
    /// Whether a row is drawn on a held card, where it leaves out what only rows at rest show,
    /// such as the line under it.
    @Entry var isOnCard = false
}

/// A `ReorderStack`'s held card behind its row: a rail's plain card (`CardFill`), shaped as a
/// plain rail row's, its node where the rail column's center is. It rises as it appears and,
/// let go, fades only once nearly over its gap, as a rail's card does.
private struct PlainCardLook: ViewModifier {
    let isReleased: Bool
    let top: CGFloat
    let shape: CardShape
    @State private var hasRisen: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(isReleased: Bool, hasRisen: Bool, top: CGFloat, shape: CardShape) {
        self.isReleased = isReleased
        self.top = top
        self.shape = shape
        _hasRisen = State(initialValue: hasRisen)
    }

    func body(content: Content) -> some View {
        content
            .background {
                if let plainNodeY = shape.plainNodeY, let columnWidth = shape.columnWidth {
                    PlainLiftedCard(
                        nodeX: railColumnLead + (columnWidth - railColumnLead) / 2,
                        plainNodeY: plainNodeY,
                        lifted: hasRisen && !isReleased ? 1 : 0,
                        top: top,
                        rest: isReleased ? top : nil,
                    )
                }
            }
            .onAppear {
                withAnimation(reduceMotion ? nil : RailDrag.lift) { hasRisen = true }
            }
    }
}

/// What shapes a `ReorderStack`'s card, at the current text size: how far down a plain rail row
/// its node is (`PlainRowNode`), and the rail column's width, whose center the node is on.
private struct CardShape {
    var plainNodeY: CGFloat?
    var columnWidth: CGFloat?
}

/// The plain card's fill and shadow, animating its rise and its top, from which it fades as it
/// settles (`RailDrag.cardOpacity`).
private struct PlainLiftedCard: View, Animatable {
    let nodeX: CGFloat
    let plainNodeY: CGFloat
    var lifted: Double
    var top: CGFloat
    let rest: CGFloat?

    var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(lifted, top) }
        set { (lifted, top) = (newValue.first, newValue.second) }
    }

    var body: some View {
        GeometryReader { proxy in
            CardFill(nodeX: nodeX, plainNodeY: plainNodeY, size: proxy.size)
                .shadow(color: .pp(.shadow), radius: RailDrag.liftedShadow)
                .opacity(RailDrag.cardOpacity(lifted: lifted, top: top, rest: rest))
        }
    }
}

/// The rail column, as a rail row's node holds it, holding `mark` where the node would be: what
/// a `ReorderStack`'s card is shaped around, and the column a list's place numbers, or its add
/// button's +, sit in, so names line up with a rail's.
public struct PlaceColumn<Mark: View>: View {
    private let mark: Mark

    public init(@ViewBuilder mark: () -> Mark) {
        self.mark = mark()
    }

    public var body: some View {
        RailNodeColumn { mark }
    }
}
