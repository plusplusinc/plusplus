import SwiftUI

/// Rows one under the other that a hold lifts and a drag puts in a new order, as an exercise is
/// on the workout screen, with no rail, no nodes, and nothing to pair: the same hold
/// (`RailLiftGesture`, `RailDrag.hold`), a card of the same raised fill (`PlainCardLook`, level,
/// its soft shadow all around, rising on `.nudge`), `.rowPlaced` as it lifts and `.slotPassed`
/// as the gap moves to a new slot, the rows moving aside on `.nudge`, and the drop settling on
/// `.nudge` as `onMove` takes the new order in the same transaction, so no row moves. Inside a
/// scroll view with `railAutoscroll`, a row dragged toward its edges scrolls it, and one let go
/// over a bar goes back on `.railChange`. With Reduce
/// Motion, the card and the rows move at once; the haptics stay.
///
/// The row named by `arriving` is in the stack but takes no space, draws nothing, takes no hold,
/// and VoiceOver does not reach it. Let go, it enters in one plain move on the change's own
/// animation: its place opens, the rows below moving down in step, as it fades in
/// (`PlainArrival`). With Reduce Motion the place is there at once and it fades in. A row taken
/// out fades quickly, as a rail's does, so a swipe's row closing back as its
/// action runs is not seen sliding, while the rows below close the gap on the change's own
/// animation.
///
/// While `isRearranging`, a new order's rows go to their places each on its own held card: a row
/// that moves rises into the card's look over the first `RailDrag.settleReach` of its way, draws
/// above the rows that stay, and settles over the last, so the whole takes as long as the move
/// (`RearrangeLift`). Two moving cards
/// that pass draw one over the other in the rows' order; a row that doesn't move stays flat.
/// The lines between the rows belong to the places, not the rows: as the move starts the rows
/// leave theirs off and the stack fades them where they were (`LeavingLines`), and once the rows
/// have landed their lines fade back in, so no line travels or is half covered
/// (`isRearranging`). With Reduce Motion it is never on. The last row shown has no line, whichever
/// it is as a drag moves the gap (`isLastRow`).
///
/// Where the gap opens is `RailDrag`'s arithmetic, with no groups.
public struct ReorderStack<Data: RandomAccessCollection, Row: View>: View
    where Data.Element: Identifiable
{
    typealias RowID = Data.Element.ID

    let data: Data
    let onMove: ([RowID]) -> Void
    let row: (Data.Element) -> Row
    /// Whether a hold lifts a row: off, the rows stay put, as Routine's while Shuffle is on.
    let isMovable: Bool
    /// Whether a new order's moving rows ride on held cards, as Routine's do as Shuffle turns.
    let isRearranging: Bool
    /// The row waiting to enter, if any.
    let arriving: RowID?
    /// Drawn at a moment of a drag: how far below its gap the card is, already risen.
    let momentOffset: CGFloat?
    /// Drawn at a moment of a rearrangement: the order the rows leave, and how far along their
    /// ways to `data`'s order they are, from 0 to 1.
    let rearrangedFrom: (order: [RowID], progress: CGFloat)?

    @State private var drag: RailDragState<RowID>?
    /// The card's top, in the stack's space: its own state, so the finger moves it with no
    /// animation as the same move sends the gap on an animated one.
    @State private var cardTop: CGFloat = 0
    @State private var heights = RowHeights<RowID>()
    /// Each row's top as last laid out at rest: where a rearrangement's moves start from.
    @State private var settledTops = SettledTops<RowID>()
    /// Counts heights measured while a row is held, which move its gap and card.
    @State private var remeasured = 0
    /// Counts heights that changed at rest, which move the rows' tops a rearrangement starts
    /// from: unread, the first one started every row at the top.
    @State private var resized = 0
    @State private var lifts = 0
    @State private var ticks = 0
    @Environment(\.railEdges) private var edges
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Rows a hold lifts and a drag moves: `onMove` is called with the rows' new order, unless a
    /// row was dropped where it started. Unless `isMovable`, a hold lifts nothing. The row
    /// `arriving` names waits, drawing nothing, until it is let go. While `isRearranging`, rows
    /// a new order moves ride on held cards.
    public init(
        _ data: Data,
        isMovable: Bool = true,
        isRearranging: Bool = false,
        arriving: Data.Element.ID? = nil,
        onMove: @escaping ([Data.Element.ID]) -> Void,
        @ViewBuilder row: @escaping (Data.Element) -> Row,
    ) {
        self.init(
            data,
            drag: nil,
            isMovable: isMovable,
            isRearranging: isRearranging,
            arriving: arriving,
            onMove: onMove,
            row: row,
        )
    }

    public var body: some View {
        let cardY = drag.map { drag in
            momentOffset.map { gapTop(lifting: drag.lifted, at: drag.slot) + $0 } ?? cardTop
        }
        let rows = shownRows
        // Only a rearrangement reads them, and none starts while a row is held.
        let tops = drag == nil ? tops(of: rows) : [:]
        let starts = startTops
        // A row waiting to enter is last only as it enters.
        let last = rows.last { $0.id != arriving }?.id
        RailStack {
            ForEach(rows) { item in
                let isArriving = item.id == arriving
                row(item)
                    .environment(\.isLastRow, item.id == last)
                    // In the gap, the row is on the card.
                    .opacity(item.id == drag?.lifted ? 0 : 1)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                        let isNew = heights.byID[item.id] != height
                        heights.byID[item.id] = height
                        if drag != nil {
                            remeasured += 1
                        } else if isNew {
                            resized += 1
                        }
                    }
                    .modifier(PlainArrival(isArriving: isArriving))
                    .transition(.asymmetric(
                        insertion: .identity,
                        removal: .opacity.animation(.quickChange),
                    ))
                    .accessibilityHidden(isArriving)
                    // The lift's top animates only on a rearrangement's move: at rest it keeps
                    // up with the rows at once, so a drag's, a remove's, or an arrival's motion
                    // doesn't draw it a frame at a time for no lift.
                    .transaction { [isRearranging] transaction in
                        if !isRearranging {
                            transaction.animation = nil
                        }
                    } body: {
                        let rest = tops[item.id] ?? 0
                        let start = starts[item.id] ?? rest
                        $0.modifier(RearrangeLift(
                            isOn: isRearranging,
                            top: start + (rest - start) * (rearrangedFrom?.progress ?? 1),
                            start: start,
                            rest: rest,
                            isMoment: rearrangedFrom != nil,
                        ))
                    }
                    .liftable(
                        isEnabled: isMovable && arriving == nil,
                        columnWidth: 0,
                        allowsColumn: false,
                    ) {
                        dragged(item.id, $0, at: $1)
                    }
            }
        }
        .environment(\.isRearranging, isRearranging)
        .overlay(alignment: .top) {
            if isRearranging {
                // Drawn at a moment, there only at the start: they fade on `.quickChange`, under
                // a third of the move's `.rearrange`.
                LeavingLines(
                    at: settledLines(of: rows, from: starts),
                    shown: rearrangedFrom.map { $0.progress > 0 ? 0 : 1 },
                )
                .transition(.identity)
            }
        }
        .overlay(alignment: .top) {
            if let drag, let cardY {
                card(drag, at: cardY)
                    .environment(\.isLastRow, drag.lifted == last)
            }
        }
        .coordinateSpace(.named(RailDrag.space))
        .preference(key: HoldsRow.self, value: drag != nil)
        // Torn down mid-hold, the list stops scrolling for it.
        .onDisappear {
            if drag != nil {
                edges?.letGo()
            }
        }
        .onChange(of: data.map(\.id)) { _, ids in forget(rowsNotIn: Set(ids)) }
        .sensoryFeedback(.rowPlaced, trigger: lifts)
        .sensoryFeedback(.slotPassed, trigger: ticks)
    }

    /// The rows in the order they show: with a row held, the order a drop now would make.
    private var shownRows: [Data.Element] {
        guard let drag else { return Array(data) }
        let byID = Dictionary(data.map { ($0.id, $0) }) { first, _ in first }
        return RailDrag.order(data.map(\.id), moving: drag.lifted, to: drag.shownSlot)
            .compactMap { byID[$0] }
    }

    /// Each row's top in the stack, as laid out: the rows above it at their measured heights, a
    /// row waiting to enter taking none. At rest, recorded as where a rearrangement starts from;
    /// kept while rearranging, so a move's start stays where it was before the new order. Not
    /// worked out while a row is held, the drop's rows recorded once it has settled.
    private func tops(of rows: [Data.Element]) -> [RowID: CGFloat] {
        _ = resized
        let tops = tops(inOrder: rows.map(\.id))
        if !isRearranging {
            settledTops.byID = tops
        }
        return tops
    }

    /// Each row's top with the rows in the order `ids`, at their measured heights.
    private func tops(inOrder ids: [RowID]) -> [RowID: CGFloat] {
        var tops: [RowID: CGFloat] = [:]
        var top: CGFloat = 0
        for id in ids {
            tops[id] = top
            if id != arriving {
                top += heights.byID[id] ?? 0
            }
        }
        return tops
    }

    /// Where a rearrangement's rows start from: their tops as last laid out at rest, or, drawn at
    /// a moment of one, in the order they leave.
    private var startTops: [RowID: CGFloat] {
        rearrangedFrom.map { tops(inOrder: $0.order) } ?? settledTops.byID
    }

    /// Where the lines under the rows were before a rearrangement: under each row's place where it
    /// started (`starts`), but the last.
    private func settledLines(of rows: [Data.Element], from starts: [RowID: CGFloat]) -> [CGFloat] {
        rows.compactMap { item in
            starts[item.id].map { $0 + (heights.byID[item.id] ?? 0) }
        }
        .sorted()
        .dropLast()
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
                withAnimation(reduceMotion ? nil : .nudge) { drag?.isOverBar = overBar }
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
        withAnimation(reduceMotion ? nil : .nudge) { drag?.slot = slot }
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
        withAnimation(reduceMotion ? nil : goingBack ? .railChange : .nudge) {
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
                // Let go, it takes back its line and fill as the card lowers, or they would
                // appear in one frame as the row takes the card's place.
                .environment(\.onCard, !drag.isReleased)
                // As tall as in the rows, not as tall as the stack it is over.
                .fixedSize(horizontal: false, vertical: true)
                .modifier(PlainCardLook(
                    isReleased: drag.isReleased,
                    hasRisen: momentOffset != nil,
                    top: y,
                ))
                .offset(y: y)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

extension ReorderStack {
    /// A row held or settling that has gone from the data holds no drag, so the list stops
    /// scrolling for it and another row lifts.
    private func forget(rowsNotIn ids: Set<RowID>) {
        guard let held = drag, !ids.contains(held.lifted) else { return }
        if !held.isReleased {
            edges?.letGo()
        }
        drag = nil
    }

    /// Rows at a moment of a drag, so a preview or a snapshot can draw it.
    init(
        _ data: Data,
        drag: RailDragState<RowID>?,
        cardOffset: CGFloat = 0,
        isMovable: Bool = true,
        isRearranging: Bool = false,
        arriving: RowID? = nil,
        onMove: @escaping ([RowID]) -> Void = { _ in },
        @ViewBuilder row: @escaping (Data.Element) -> Row,
    ) {
        self.data = data
        self.isMovable = isMovable
        self.isRearranging = isRearranging
        self.arriving = arriving
        self.onMove = onMove
        self.row = row
        _drag = State(initialValue: drag)
        momentOffset = drag == nil ? nil : cardOffset
        rearrangedFrom = nil
    }

    /// Rows at a moment of a rearrangement from the order `earlier`, `progress` of the way to
    /// `data`'s, so a preview or a snapshot can draw it.
    init(
        _ data: Data,
        rearrangingFrom earlier: [RowID],
        progress: CGFloat,
        @ViewBuilder row: @escaping (Data.Element) -> Row,
    ) {
        self.data = data
        isMovable = false
        isRearranging = true
        arriving = nil
        onMove = { _ in }
        self.row = row
        _drag = State(initialValue: nil)
        momentOffset = nil
        rearrangedFrom = (earlier, progress)
    }
}
