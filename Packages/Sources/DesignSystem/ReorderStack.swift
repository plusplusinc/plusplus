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
/// The drag is the page's, `drag`, one for all its stacks: the page draws the held card and plays
/// the haptics (`reorderDrag(_:card:entry:onCross:)`), and the stack only reports its rows' holds
/// and shows its gap. Held over another stack, the row's own closes up as a gap opens there, both
/// on `.nudge`, and let go it is that stack's; `onMove` is only for a drop in its own.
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
public struct ReorderStack<Data: RandomAccessCollection, StackID: Hashable, Row: View>: View
    where Data.Element: Identifiable
{
    typealias RowID = Data.Element.ID

    let data: Data
    /// Which of the page's stacks this is, to `drag`.
    let id: StackID
    let drag: ReorderDrag<StackID, RowID>
    let onMove: ([RowID]) -> Void
    let row: (Data.Element) -> Row
    /// Whether a hold lifts a row: off, the rows stay put, as Routine's while Shuffle is on.
    let isMovable: Bool
    /// Whether a new order's moving rows ride on held cards, as Routine's do as Shuffle turns.
    let isRearranging: Bool
    /// The row waiting to enter, if any.
    let arriving: RowID?
    /// Drawn at a moment of a rearrangement: the order the rows leave, and how far along their
    /// ways to `data`'s order they are, from 0 to 1.
    let rearrangedFrom: (order: [RowID], progress: CGFloat)?

    /// Each row's top as last laid out at rest: where a rearrangement's moves start from.
    @State private var settledTops = SettledTops<RowID>()
    /// Counts heights that changed at rest, which move the rows' tops a rearrangement starts
    /// from: unread, the first one started every row at the top.
    @State private var resized = 0
    @Environment(\.railEdges) private var edges
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Rows a hold lifts and a drag moves, in the page's `drag` as `id`: `onMove` is called with
    /// the rows' new order, unless a row was dropped where it started. Unless `isMovable`, a hold
    /// lifts nothing. The row `arriving` names waits, drawing nothing, until it is let go. While
    /// `isRearranging`, rows a new order moves ride on held cards.
    public init(
        _ data: Data,
        id: StackID,
        drag: ReorderDrag<StackID, Data.Element.ID>,
        isMovable: Bool = true,
        isRearranging: Bool = false,
        arriving: Data.Element.ID? = nil,
        onMove: @escaping ([Data.Element.ID]) -> Void,
        @ViewBuilder row: @escaping (Data.Element) -> Row,
    ) {
        self.data = data
        self.id = id
        self.drag = drag
        self.isMovable = isMovable
        self.isRearranging = isRearranging
        self.arriving = arriving
        self.onMove = onMove
        self.row = row
        rearrangedFrom = nil
    }

    public var body: some View {
        let held = drag.held
        let ids = data.map(\.id)
        let byID = Dictionary(data.map { ($0.id, $0) }) { first, _ in first }
        let items = held?.items(ids, in: id) ?? ids.map(ReorderItem.row)
        // Only a rearrangement reads them, and none starts while a row is held.
        let tops = held == nil ? tops(of: ids) : [:]
        let starts = startTops
        // A row waiting to enter is last only as it enters, and one over another stack isn't here.
        let last = items
            .last { $0 != arriving.map(ReorderItem.row) && held?.isAway($0, from: id) != true }
        RailStack {
            ForEach(items, id: \.self) { item in
                switch item {
                case let .row(rowID):
                    if let element = byID[rowID] {
                        shown(
                            element,
                            isLast: item == last,
                            isLifted: held?.isLifted(item, in: id) == true,
                            isAway: held?.isAway(item, from: id) == true,
                            lift: lift(of: rowID, from: starts, to: tops),
                        )
                    }
                case .gap:
                    Color.clear
                        .frame(height: held?.height)
                        .transition(.identity)
                }
            }
        }
        .environment(\.isRearranging, isRearranging)
        .overlay(alignment: .top) {
            if isRearranging {
                // Drawn at a moment, there only at the start: they fade on `.quickChange`, under
                // a third of the move's `.rearrange`.
                LeavingLines(
                    at: settledLines(of: ids, from: starts),
                    shown: rearrangedFrom.map { $0.progress > 0 ? 0 : 1 },
                )
                .transition(.identity)
            }
        }
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .named(RailDrag.space))
        } action: { frame in
            drag.place(of: id).frame = frame
            drag.measured()
        }
        // Torn down mid-hold, the page stops scrolling for it.
        .onDisappear { drag.forget(id) }
        .onChange(of: ids, initial: true) { _, ids in
            drag.place(of: id).ids = ids
            drag.forget(rowsNotIn: ids, of: id)
        }
    }

    /// A row in its place: `isLifted`, the page draws it on its card, and `isAway`, over another
    /// stack, so it takes no room here.
    private func shown(
        _ element: Data.Element,
        isLast: Bool,
        isLifted: Bool,
        isAway: Bool,
        lift: RearrangeLift,
    ) -> some View {
        let isArriving = element.id == arriving
        return row(element)
            .environment(\.isLastRow, isLast)
            // In the gap, the row is on the card.
            .opacity(isLifted ? 0 : 1)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                let place = drag.place(of: id)
                let isNew = place.heights[element.id] != height
                place.heights[element.id] = height
                if drag.held != nil {
                    drag.measured()
                } else if isNew {
                    resized += 1
                }
            }
            .modifier(PlainArrival(isArriving: isArriving || isAway))
            .transition(.asymmetric(
                insertion: .identity,
                removal: .opacity.animation(.quickChange),
            ))
            .accessibilityHidden(isArriving)
            // The lift's top animates only on a rearrangement's move: at rest it keeps up with
            // the rows at once, so a drag's, a remove's, or an arrival's motion doesn't draw it a
            // frame at a time for no lift.
            .transaction { [isRearranging] transaction in
                if !isRearranging {
                    transaction.animation = nil
                }
            } body: {
                $0.modifier(lift)
            }
            .liftable(
                isEnabled: isMovable && arriving == nil,
                columnWidth: 0,
                allowsColumn: false,
            ) {
                report($0, of: element.id, at: $1)
            }
    }

    /// The card `row` rides on from its top in `starts` to that in `tops`.
    private func lift(
        of row: RowID,
        from starts: [RowID: CGFloat],
        to tops: [RowID: CGFloat],
    ) -> RearrangeLift {
        let rest = tops[row] ?? 0
        let start = starts[row] ?? rest
        return RearrangeLift(
            isOn: isRearranging,
            top: start + (rest - start) * (rearrangedFrom?.progress ?? 1),
            start: start,
            rest: rest,
            isMoment: rearrangedFrom != nil,
        )
    }

    /// Each row's top in the stack, as laid out: the rows above it at their measured heights, a
    /// row waiting to enter taking none. At rest, recorded as where a rearrangement starts from;
    /// kept while rearranging, so a move's start stays where it was before the new order. Not
    /// worked out while a row is held, the drop's rows recorded once it has settled.
    private func tops(of ids: [RowID]) -> [RowID: CGFloat] {
        _ = resized
        let tops = tops(inOrder: ids)
        if !isRearranging {
            settledTops.byID = tops
        }
        return tops
    }

    /// Each row's top with the rows in the order `ids`, at their measured heights.
    private func tops(inOrder ids: [RowID]) -> [RowID: CGFloat] {
        let heights = drag.place(of: id).heights
        var tops: [RowID: CGFloat] = [:]
        var top: CGFloat = 0
        for id in ids {
            tops[id] = top
            if id != arriving {
                top += heights[id] ?? 0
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
    private func settledLines(of ids: [RowID], from starts: [RowID: CGFloat]) -> [CGFloat] {
        let heights = drag.place(of: id).heights
        return ids.compactMap { row in
            starts[row].map { $0 + (heights[row] ?? 0) }
        }
        .sorted()
        .dropLast()
    }

    /// A step of the hold on `row`, with the finger at `finger`.
    private func report(_ phase: RailDrag.Phase, of row: RowID, at finger: RailDrag.Finger) {
        switch phase {
        case .began:
            drag.lift(row, in: id, at: finger, edges: edges, reduceMotion: reduceMotion)
        case .changed:
            drag.move(row, of: id, to: finger)
        case .ended, .cancelled:
            drag.letGo(row, of: id, at: finger, cancelled: phase == .cancelled, onMove: onMove)
        }
    }
}

extension ReorderStack where StackID == Int {
    /// Rows at a moment of a rearrangement from the order `earlier`, `progress` of the way to
    /// `data`'s, so a preview or a snapshot can draw it.
    init(
        _ data: Data,
        rearrangingFrom earlier: [RowID],
        progress: CGFloat,
        @ViewBuilder row: @escaping (Data.Element) -> Row,
    ) {
        self.data = data
        id = 0
        drag = ReorderDrag()
        isMovable = false
        isRearranging = true
        arriving = nil
        onMove = { _ in }
        self.row = row
        rearrangedFrom = (earlier, progress)
    }
}
