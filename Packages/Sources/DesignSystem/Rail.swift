import SwiftUI

/// Rows on a rail, one for each element of `data`: a line runs through the rows' nodes, from
/// the first node to the last, above the view at the rail's end, such as room for a button
/// floating over the list.
///
/// Rows stack with no spacing. Each is made with `railRow()`, which gives it its node, its
/// height, and its own stretch of the line, so nodes fall at an even rhythm whether a row has
/// one line or two, and anything applied to the row, such as swipe actions, carries its node
/// and its stretch of line with it. At rest the stretches abut and read as one line. A row removed
/// fades out quickly.
///
/// The row named by `arriving` is in the rail but takes no space and draws nothing, and the line
/// still ends at the node above. When `arriving` lets it go in a transaction marked
/// `isRailEntry`, it enters (`RailEntry`): its place opens as the line grows down to it, and its
/// node lands in `railJoin`, the color of something joining the rail, then settles to its own
/// color, as its content lands in its own colors. A row let go in any other transaction, or
/// added with no `arriving`, takes that transaction's animation.
///
/// Given `onMove`, a hold on a row's content lifts it into a card under the finger, and a drag
/// opens a gap where it would land, the rows moving aside; a drop calls `onMove` with the slot.
/// Inside a scroll view with `railAutoscroll`, a row dragged toward its edges scrolls it, and one
/// let go over a bar goes back.
///
/// Rows in `links` are joined to the row after them, into a group, a superset, with a loop beside
/// the line. A row dragged by its content to a group's edge can land just inside it, the loop
/// wrapping the gap, or just outside; the slot `onMove` gets says which. Held still over a plain
/// neighbor, it pairs with it. While a drop would leave the held row in a superset, a well
/// under its rows shows that superset as the drop would leave it, the card over it, where the
/// thumb covers its loop; with `railAutoscroll`, the list scrolls to make room for it where the
/// rail has none above, the rail and the card staying still on the screen.
///
/// A group whose rows are all in `doneOnce` goes round once, so its loop has no heads: a line that
/// only joins them (`GroupLoop`), at rest, as it stretches, and held alike.
///
/// Given `regroup`, a hold on a row's node starts a drag that draws a group instead, the rows
/// staying put: the rows from the held one to the one under the finger sit in one well, and the
/// loops show what a drop would make, all in their own colors. A drop commits it, and the new
/// group's loop flashes in `railJoin`, as a new node does.
///
/// Given `cards`, every row is in one of them, in the rows' order, each on a ground of its own
/// under its head, and the line runs on through them and the gaps between. `cardViews` is what a
/// card holds beside its rows. A row drags from card to card: the end of one and the start of the
/// next are two places. Without cards, the rows are on the screen itself. A card made or removed
/// in a transaction marked `isCardChange` opens or closes with the rows (`RailGround`), and the
/// line
/// stays whole through it only while `isMoving`.
public struct Rail<
    Data: RandomAccessCollection, Row: View, End: View, Head: View, Empty: View,
>: View
    where Data.Element: Identifiable
{
    typealias RowID = Data.Element.ID

    let data: Data
    let cards: [RailCard<RowID>]
    let cardViews: RailCardViews<Head, Empty>
    let arriving: RowID?
    /// The row a workout is on, whose node shows it in green, pulsing.
    private let current: RowID?
    /// The rows whose sets are all done in a workout, whose nodes show it in purple.
    private let done: Set<RowID>
    /// Whether the current row has a set logged that stays on it, not yet shown: its node rests
    /// small and gray until it is (`SetBeat`).
    private let isSetHeld: Bool
    /// A pulse from one row's node to another's, as a workout moves on (`RailPulse`).
    let pulse: RailPulse<RowID>?
    /// The row whose rest the workout's dot waits at, beside the word "Rest", for the rest's
    /// length: the current node's size and steady green, on bare rail.
    let restDot: RowID?
    /// Whether a workout is moving on from one row to another, or a card is being made or removed:
    /// the rows change height or place on the move's animation, so the rail draws every stroke
    /// once, as while a row is held.
    private let isMoving: Bool
    let onMove: ((RowID, RailSlot<RowID>) -> Void)?
    let links: Set<RowID>
    /// The rows with one set, and those in a group with one round.
    let doneOnce: Set<RowID>
    let regroup: RailRegroup<RowID>?
    /// What a hold on a row's content offers in a menu, before a drag moves it; nil, or at the
    /// accessibility text sizes (`offersMenu`), a hold lifts the row at once.
    let menu: ((RowID) -> [RailMenuItem])?
    let row: (Data.Element) -> Row
    private let end: End
    /// Drawn at a moment of a drag: how far below its gap the card is, already risen.
    let momentOffset: CGFloat?
    /// Drawn at a moment of a drag or a node's hold, its well already shown.
    let isMoment: Bool

    // State and inputs the node hold reads are internal, not private, so it can live in its own
    // files (`Rail+Regroup.swift`, `Rail+Rows.swift`).

    /// The row held and dragged, if any: the rows show in the order they would take if it were
    /// dropped now, and it draws as a card under the finger.
    @State var drag: RailDragState<RowID>?
    /// The row whose node is held, drawing a group, if any.
    @State var regrouping: RailRegroupState<RowID>?
    /// The cards left out when a row was let go, until it has settled (`hiddenCards`).
    @State var hiddenAtDrop: Set<UUID>?
    /// Counts each row's group made by a node's drop, which flashes its loop in `railJoin`.
    @State var flashes: [RowID: Int] = [:]
    /// How far down each row its node is, at rest.
    @State var nodeInsets: [RowID: CGFloat] = [:]
    /// How far below its row's top the held card's fill starts (`HeldCardInset`): on the current
    /// exercise, where its superset's well wraps it.
    @State var heldCardInset: CGFloat = 0
    /// Where a row's node is from its top leading corner, as the rows report it, the same on
    /// every row: what places a superset's well.
    @State var railNode: CGPoint?
    /// The rows swiped open, whose groups hide their loops.
    @State var swiped: Set<RowID> = []
    /// The card's top, in the rail's space. It is its own state, so the finger moves it with no
    /// animation even as the same move sends the gap, and the rows, on an animated one.
    @State var cardTop: CGFloat = 0
    /// Each row's height, read when a drag starts and as it moves, to place the gap. Kept out of
    /// the view's state, so a row's place opening, frame by frame, doesn't redraw the rail.
    @State var heights = RowHeights<RowID>()
    /// Counts heights measured while a row or a node is held, which move its gap and card, or
    /// its field.
    @State var remeasured = 0
    /// The rail column's width, where a press lifts nothing.
    @State var columnWidth: CGFloat = 0
    /// A light impact: a row lifted or a node held, and a group dropped.
    @State var lifts = 0
    @State var ticks = 0
    /// The card resting over a plain neighbor, counting down to pairing with it.
    @State var dwell: RailDwell<RowID>?
    /// A firmer impact: a held row paired with its neighbor.
    @State var pairs = 0
    /// The scroll view's edges, when it scrolls for a held row (`railAutoscroll`).
    @Environment(\.railEdges) var edges
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) var textSize
    /// Whether the rows are resizing on an animation, as at a workout's Start and End
    /// (`listResizes(_:)`): a stretch of loop changes length faster than a head grows over it,
    /// so its heads ease to their new places (`GroupLoop`).
    @Environment(\.isListResizing) private var isResizing
    /// Whether the rows change as a finished workout and the workout turn into each other
    /// (`RowTurn`).
    @Environment(\.isRailTurning) private var isTurning
    @ScaledLoopPen var pen

    /// A rail whose rows a hold lifts and a drag moves, when `onMove` is given: it is called
    /// with the row and where it was dropped, unless that is where it started.
    public init(
        _ data: Data,
        links: Set<Data.Element.ID> = [],
        doneOnce: Set<Data.Element.ID> = [],
        arriving: Data.Element.ID? = nil,
        current: Data.Element.ID? = nil,
        done: Set<Data.Element.ID> = [],
        isSetHeld: Bool = false,
        pulse: RailPulse<Data.Element.ID>? = nil,
        restDot: Data.Element.ID? = nil,
        isMoving: Bool = false,
        cards: [RailCard<Data.Element.ID>] = [],
        cardViews: RailCardViews<Head, Empty> = .none,
        onMove: ((Data.Element.ID, RailSlot<Data.Element.ID>) -> Void)? = nil,
        regroup: RailRegroup<Data.Element.ID>? = nil,
        menu: ((Data.Element.ID) -> [RailMenuItem])? = nil,
        @ViewBuilder row: @escaping (Data.Element) -> Row,
        @ViewBuilder end: () -> End,
    ) {
        self.init(
            data,
            links: links,
            doneOnce: doneOnce,
            arriving: arriving,
            current: current,
            done: done,
            isSetHeld: isSetHeld,
            pulse: pulse,
            restDot: restDot,
            isMoving: isMoving,
            cards: cards,
            cardViews: cardViews,
            onMove: onMove,
            regroup: regroup,
            menu: menu,
            drag: nil,
            row: row,
            end: end,
        )
    }

    /// A rail at a moment of a drag, so a preview or a snapshot can draw it.
    init(
        _ data: Data,
        links: Set<RowID> = [],
        doneOnce: Set<RowID> = [],
        arriving: RowID? = nil,
        current: RowID? = nil,
        done: Set<RowID> = [],
        isSetHeld: Bool = false,
        pulse: RailPulse<RowID>? = nil,
        restDot: RowID? = nil,
        isMoving: Bool = false,
        cards: [RailCard<RowID>] = [],
        cardViews: RailCardViews<Head, Empty> = .none,
        onMove: ((RowID, RailSlot<RowID>) -> Void)? = nil,
        regroup: RailRegroup<RowID>? = nil,
        menu: ((RowID) -> [RailMenuItem])? = nil,
        drag: RailDragState<RowID>?,
        regrouping: RailRegroupState<RowID>? = nil,
        cardOffset: CGFloat = 0,
        @ViewBuilder row: @escaping (Data.Element) -> Row,
        @ViewBuilder end: () -> End,
    ) {
        self.data = data
        self.cards = cards
        self.cardViews = cardViews
        self.links = links
        self.doneOnce = doneOnce
        self.arriving = arriving
        self.current = current
        self.done = done
        self.isSetHeld = isSetHeld
        self.pulse = pulse
        self.restDot = restDot
        self.isMoving = isMoving
        self.onMove = onMove
        self.regroup = regroup
        self.menu = menu
        _drag = State(initialValue: drag)
        _regrouping = State(initialValue: regrouping)
        self.row = row
        self.end = end()
        momentOffset = drag == nil ? nil : cardOffset
        isMoment = drag != nil || regrouping != nil
    }

    public var body: some View {
        let shown = shownRows
        let cardY = drag.map(cardY)
        let well = drag.flatMap { drag in
            cardY.flatMap { heldWell(drag, cardY: $0, cardInset: heldCardInset) }
        }
        // The lifted row is in the gap, so the line runs from the first row left on the rail to
        // the last, through the gap where the gap is between them.
        let first = shown.first?.id
        // Until the arriving row enters, the line ends at the node above it.
        let lastOnLine = shown.last { $0.id != arriving }?.id
        let ids = shown.map(\.id)
        let shownLinks = RailLink.links(ids, joined: shownJoined)
        let once = shownDoneOnce(ids)
        // The row below each: its node, and whether the group ends at it.
        let below = Dictionary(uniqueKeysWithValues: zip(ids, ids.dropFirst()).map { id, next in
            (id, (node: nodeInsets[next], ends: shownLinks[next] == .last))
        })
        let hiddenLoops = loopsHidden(ids)
        let pieces = pieces(shown)
        let shifts = pairShifts(pieces)
        let room = drag.map(roomAbove) ?? 0
        // Held, the rail draws every stroke once, under the rows, rather than each row its own;
        // and while a workout moves on, as a row's own stretch of loop is drawn from its height
        // at the move's end at once, inside a row still drawn at its height before.
        let isHeld = drag != nil || regrouping != nil
        // So does a list resizing with an empty card in it, which Start takes out and End puts
        // back: the stretches through that card fade with it, and left a hole in the line.
        let drawsOnce = isHeld || isMoving || (isResizing && cards.contains(where: isEmpty))
        RailStack {
            // Each row learns its place from the rail. Rows taken as a view's subviews could
            // not: a subview resolves in its container's environment, not one set on it.
            ForEach(pieces) { piece in
                let shift = shifts.pieces[piece.id] ?? 0
                switch piece {
                case let .row(item):
                    let isArriving = item.id == arriving
                    let place = RailPlace(
                        isFirst: item.id == first,
                        isLast: isArriving || item.id == lastOnLine,
                        isArriving: isArriving,
                        isGap: item.id == drag?.lifted,
                        drawsOwnLine: !drawsOnce,
                        easesHeads: isResizing && !drawsOnce,
                        link: shownLinks[item.id] ?? .solo,
                        repeats: !once.contains(item.id),
                        flashes: flashes[item.id] ?? 0,
                        isLoopHidden: hiddenLoops.contains(item.id),
                        look: RailNodeLook(
                            isCurrent: item.id == current,
                            isSetHeld: isSetHeld,
                            isDone: done.contains(item.id),
                        ),
                        nodeBelow: below[item.id]?.node,
                        groupEndsBelow: below[item.id]?.ends ?? false,
                        inset: rowInset,
                    )
                    // An arriving row's place opens with its entry's shot, so the end view is
                    // pushed down as far as the line has grown, on every frame.
                    OpeningSpace(progress: isArriving ? 0 : 1) {
                        row(item)
                            .environment(\.railPlace, place)
                            // Inside the card's padding, which would read as a swipe.
                            .coordinateSpace(.named(SwipeReport.space))
                            .onPreferenceChange(RailRowSwiped.self) { noteSwipe(item.id, $0) }
                            .modifier(inCard(item.id))
                    }
                    .entry(RailEntry.space(reduceMotion: reduceMotion), value: isArriving)
                    .offset(y: shift)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                        heights.byID[item.id] = height
                        noteRemeasured()
                    }
                    .reportingFrame { heights.frames[item.id] = $0 }
                    .liftable(
                        isEnabled: (onMove != nil || regroup != nil) && arriving == nil,
                        columnWidth: rowInset + columnWidth,
                        allowsColumn: regroup != nil,
                        allowsContent: !offersMenu,
                        onPhase: { dragged(item.id, $0, at: $1) },
                    )
                    .reportingNode(of: item.id)
                    .reportingRestStop(of: item.id)
                    // Last: the modifiers above drop it. A row's swipe closes when its action
                    // runs, so a deleted row fades as it slides back, while the rows below close
                    // the gap. An arriving row draws nothing until its entry, so its fade shows
                    // nothing.
                    .transition(isTurning ? AnyTransition(RowTurn()) : .opacity)
                case let .head(edge):
                    cardHead(edge, drawsLine: !drawsOnce, shift: shift)
                case let .foot(edge):
                    cardFoot(edge, drawsLine: !drawsOnce, shift: shift)
                }
            }
            // Between the last row and the end view, as the design has it.
            end.padding(.top, data.isEmpty && cards.isEmpty ? 0 : Spacing.xxs)
                .offset(y: shifts.end)
                .reportingFrame { heights.end = $0 }
        }
        .onPreferenceChange(RowNodeInsets.self) { noteNodeInsets($0) }
        // While a row or its node is held, the rail's strokes are drawn once, here, under the
        // rows: rows trading places move toward each other, so their own stretches, each moving
        // with its row, would part or overlap until the rows settle, and the loops change shape
        // in one drawing as the rows move. It gives way to the rows' own at once.
        .backgroundPreferenceValue(RowNodes.self) { nodes in
            if drawsOnce {
                GeometryReader { strokes(nodes, in: $0, cardY: cardY) }
                    .transition(.identity)
            }
        }
        .background { spanField() }
        .background { drawnWells(held: well) }
        .backgroundPreferenceValue(CardEdges.self) { edges in
            GeometryReader { grounds(edges, in: $0) }
        }
        .modifier(holdMenu)
        .coordinateSpace(.named(RailDrag.space))
        // The pulse, over the rows' strokes and nodes, from the nodes as they are on each frame.
        .overlayPreferenceValue(RowNodes.self) { nodes in
            GeometryReader { pulseRun(nodes, in: $0) }
        }
        // The card, over the rows it passes and the rail's end. It is placed in the rail's space,
        // where the finger is, not in the row's place, which moves as the gap does.
        .overlayPreferenceValue(RowNodes.self) { nodes in
            heldCard(nodes, at: cardY)
        }
        .onPreferenceChange(HeldCardInset.self) { heldCardInset = $0 }
        // Room above the rows for what a held row's superset shows past the rail's top, which
        // the list scrolls by, so the rows stay put and what is above the rail moves up.
        .padding(.top, edges?.room ?? room)
        // Room below the list's end, so the list can scroll as far as that room asks
        // (`RailEdges.roomBelow`).
        .padding(.bottom, edges?.roomBelow ?? 0)
        .background(alignment: .topLeading) {
            // The rail column as a row's node has it, measured at the current text size.
            RailNodeColumn()
                .fixedSize()
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { columnWidth = $0 }
        }
        // Torn down mid-hold, by a row or its node, the list stops scrolling for it.
        .onDisappear {
            if drag != nil || regrouping != nil {
                edges?.letGo()
            }
            edges?.aim(room: 0, animated: false)
        }
        .task(id: dwell) { await countDown() }
        // Read from the drag's state, so it scrolls as a pair forms, not as the finger wobbles.
        .onChange(of: room) { _, new in edges?.aim(room: new, animated: !reduceMotion) }
        // A row deleted while swiped open, or after its loop flashed, reports nothing more.
        .onChange(of: data.map(\.id)) { _, ids in forget(rowsNotIn: Set(ids)) }
        // The app leaving the front may never end the hold's touch, so it goes back now.
        .onChange(of: scenePhase) { if $1 != .active { letGo(goingBack: true) } }
        .transformPreference(RailHolding.self) { $0 = $0 || isHolding }
        .sensoryFeedback(.rowPlaced, trigger: lifts)
        .sensoryFeedback(.slotPassed, trigger: ticks)
        .sensoryFeedback(.made, trigger: pairs)
    }
}
