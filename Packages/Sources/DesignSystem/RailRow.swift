import SwiftUI

/// Where a row sits on its rail: the line starts at the first row's node and ends at the last's.
/// An arriving row holds its place, drawn empty, until it enters. A held row's place is the gap,
/// and the row draws again over the rail as the card.
struct RailPlace {
    var isFirst = true
    var isLast = true
    var isArriving = false
    var isGap = false
    /// Whether the row draws its own stretch of line and loop: not while a row or its node is
    /// held, when the rail draws every stroke once (`HeldRailDrawing`, `RailDrawing`).
    var drawsOwnLine = true
    /// Whether the row's stretch of loop eases its heads to a new length's, over a moment, rather
    /// than placing them by its length on every frame: while Start or End resizes the rows.
    var easesHeads = false
    /// The card held up off the rail, its node in the color of the text.
    var isRaised = false
    /// Where the row is in a group of rows on the rail, which a loop beside the line marks.
    var link = RailLink.solo
    /// Counts the drops that made the row's group, each flashing its stretch of loop in
    /// `railJoin`.
    var flashes = 0
    /// Whether the row's stretch of loop is hidden: a row of its group is swiped open, which
    /// slides that row's stretch away from the rest.
    var isLoopHidden = false
    /// How the row's node shows where a workout is. A value on the place, set by the rail: an
    /// environment value set on the row's label never reaches its node, a sibling inside
    /// `railRow()`.
    var look = RailNodeLook.resting
    /// How far below the row's bottom the next row's node is, as the rail last measured it at
    /// rest, and whether the row's group ends there: the row draws its group's loop from its node
    /// to that one.
    var nodeBelow: CGFloat?
    var groupEndsBelow = false
}

/// How a row's node shows where a workout is: one of four looks, so a done row that is also
/// current, or a set held on a row that is not, cannot be written.
enum RailNodeLook: Equatable {
    /// Neither current nor done: the node at its plain size, in the rail's color.
    case resting
    /// The row a workout is on: its node is larger and a steady green.
    case current
    /// The current row with a set logged that stays on it, until the key is back at the start:
    /// its node rests small and gray (`SetBeat`).
    case setHeld
    /// A row whose sets are all done in a workout: its node is filled purple.
    case done

    /// A row's look: current if the workout is on it, with a set held there if `isSetHeld`;
    /// otherwise done or resting. Current wins over done, as the node was always drawn.
    init(isCurrent: Bool, isSetHeld: Bool, isDone: Bool) {
        self = if isCurrent {
            isSetHeld ? .setHeld : .current
        } else {
            isDone ? .done : .resting
        }
    }
}

/// Where a row is in a group of rows next to each other on a rail, a superset: on its own, or
/// first, in the middle, or last of its group.
enum RailLink: Equatable {
    case solo
    case first
    case middle
    case last

    /// Each row's link in `ids`, as `joined`, the rows joined to the next, makes them.
    static func links<ID: Hashable>(_ ids: [ID], joined: Set<ID>) -> [ID: Self] {
        var links: [ID: Self] = [:]
        for (index, id) in ids.enumerated() {
            let fromAbove = index > 0 && joined.contains(ids[index - 1])
            let toBelow = index + 1 < ids.count && joined.contains(id)
            links[id] = switch (fromAbove, toBelow) {
            case (false, false): .solo
            case (false, true): .first
            case (true, true): .middle
            case (true, false): .last
            }
        }
        return links
    }
}

extension EnvironmentValues {
    @Entry var railPlace = RailPlace()
}

/// A row's node, centered in the rail column on the row's first line, as the key's icon is: the
/// icon, held invisibly in the column, gives it the key's width and baseline at every text size.
private struct RailNode: View {
    @ScaledMetric(relativeTo: .body) private var size = railNodeSize
    @ScaledMetric(relativeTo: .body) private var currentSize = currentNodeSize
    @ScaledMetric(relativeTo: .body) private var lineWidth = railLineWidth
    @Environment(\.railPlace) private var place
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let pop = RailEntry.pop(reduceMotion: reduceMotion)
        let landing = RailEntry.popStart(reduceMotion: reduceMotion)
        // A raised card's node is in the color of the text, unless it is the current one.
        let (drawnSize, color): (CGFloat, ColorToken) = switch place.look {
        case .current, .setHeld: (currentSize, .accent)
        case .done: (size, place.isRaised ? .textPrimary : .done)
        case .resting: (size, place.isRaised ? .textPrimary : .rail)
        }
        let isHeld = place.look == .setHeld && !reduceMotion
        let beat = SetBeat(held: isHeld)
        RailNodeColumn {
            Circle()
                .joiningRail(when: place.isArriving, settlingTo: color)
                // Laid out at the current node's size in every state and drawn smaller
                // (below), so becoming current changes no layout: a frame that grew as the
                // blob landed re-laid the row out unanimated, and the node jumped to the row's
                // end place while its name still waited on the move's delay.
                .frame(width: currentSize, height: currentSize)
                // A set done that stays on this exercise: the node shrinks and grays as the set
                // logs, rests so while the key does, and pops back green as the line rolls.
                // Animated from where the node is drawn, either way: a keyframe animator's
                // initial value flipped to held with its trigger, so the shrink ran from held
                // to held and the node snapped small.
                .animation(SetBeat.grayAnimation(held: isHeld)) { node in
                    node.overlay {
                        Circle().fill(.pp(.rail)).opacity(beat.gray)
                    }
                }
                .animation(SetBeat.scaleAnimation(held: isHeld)) { node in
                    node.scaleEffect(beat.scale)
                }
                // Scaled with its gray, so it grows with the node.
                .scaleEffect(drawnSize / currentSize)
                .anchorPreference(key: NodeCenter.self, value: .center) { .init(node: $0) }
                .anchorPreference(key: RailNodes.self, value: .center) { [$0] }
                // It pops from the line's tip as the line lands: shown at the line's width
                // and grown to its own size in the same moment. On the drawn size's scale,
                // so the two give the line's width.
                .scaleEffect(place.isArriving ? lineWidth / drawnSize : 1)
                .entry(pop, value: place.isArriving)
                .scaleEffect(place.isArriving ? 0 : 1)
                .entry(RailEntry.step(at: landing), value: place.isArriving)
        }
        .accessibilityHidden(true)
    }
}

extension VerticalAlignment {
    /// Where a row's content puts its node column's baseline: its first baseline, unless a name
    /// drawn larger than a row's raises the node with its letters (`GrowingName`).
    private nonisolated enum RailNodeBaseline: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat {
            context[.firstTextBaseline]
        }
    }

    nonisolated static let railNodeBaseline = VerticalAlignment(RailNodeBaseline.self)
}

/// Where a row's node's center is, so the row's stretch of line can run through it, and its rest
/// stop, where the workout's dot waits beside "Rest" (`View.restStop(_:)`).
private struct NodeCenter: PreferenceKey {
    struct Marks {
        var node: Anchor<CGPoint>?
        var rest: Anchor<CGPoint>?
    }

    static let defaultValue = Marks()

    static func reduce(value: inout Marks, nextValue: () -> Marks) {
        let next = nextValue()
        value = Marks(node: value.node ?? next.node, rest: value.rest ?? next.rest)
    }
}

private struct RailRow: ViewModifier {
    @ScaledMetric(relativeTo: .body) private var lineWidth = railLineWidth
    @ScaledMetric(relativeTo: .body) private var nodeSize = railNodeSize
    @Environment(\.railPlace) private var place
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        RailRowLayout(nodeSize: nodeSize) {
            RailNode()
            content
                .modifier(RailRowContentFrame())
                .opacity(place.isArriving ? 0 : 1)
                .offset(y: place.isArriving && !reduceMotion ? -Spacing.xs : 0)
                .entry(
                    RailEntry.content(reduceMotion: reduceMotion),
                    value: place.isArriving,
                )
                .committing(when: place.isArriving)
        }
        .modifier(SwipeReport())
        // The row's rest stop, among its marks, so its line can reach the dot waiting there.
        .backgroundPreferenceValue(RestStops.self) { stops in
            Color.clear.preference(key: NodeCenter.self, value: .init(rest: stops.first))
        }
        // In the gap, the node and content are on the card.
        .opacity(place.isGap ? 0 : 1)
        // The row's stretch of line, top edge to bottom edge through its node, or from the node
        // on the first row and to it on the last, drawn as part of the row so it moves with it.
        // It is drawn in two, above and below the node, so the parts an entry adds can each grow
        // on their own stretch of the shot while the rest stays as it was.
        .backgroundPreferenceValue(NodeCenter.self) { marks in
            GeometryReader { proxy in
                let center = marks.node
                let rest = marks.rest.map { proxy[$0].y }
                // While a row is held, the rail draws every stroke once, under the rows, and the
                // card draws it again over its fill. The row's own strokes are kept then, only
                // hidden, so a group a drop makes flashes, and so they show again at once, in the
                // frame the rail's drawing goes: added back, they would fade in on the
                // transaction that lets go, and the line would go missing for a moment.
                if let center {
                    let node = proxy[center]
                    Group {
                        GroupLoop(
                            node: node,
                            height: proxy.size.height,
                            link: place.link,
                            flashes: place.flashes,
                            nodeBelow: place.nodeBelow,
                            endsBelow: place.groupEndsBelow,
                            eases: place.easesHeads,
                        )
                        .opacity(place.isLoopHidden ? 0 : 1)
                        .animation(.nudge, value: place.isLoopHidden)
                        spine(node: node, height: proxy.size.height, rest: rest)
                    }
                    // The rail's drawing gives way to them at once, the two drawn alike.
                    .opacity(place.drawsOwnLine ? 1 : 0)
                    .transaction(value: place.drawsOwnLine) { $0.animation = nil }
                }
            }
        }
    }

    /// The row's stretch of line, above its node and below it. On the first row it reaches up to
    /// a rest open above the node, and on the last down to one under it, so the dot waiting at
    /// the rest sits on the line; it grows and goes with the rest's room, which moves the stop.
    @ViewBuilder
    private func spine(node: CGPoint, height: CGFloat, rest: CGFloat?) -> some View {
        let top = place.isFirst ? min(node.y, rest ?? node.y) : 0
        let above = place.isArriving ? top : node.y
        let below = place.isLast ? max(node.y, rest ?? node.y) : height
        let split = RailEntry.split(height: height, node: node.y)
        Rectangle()
            .fill(.pp(.rail))
            .frame(width: lineWidth, height: above - top)
            .position(x: node.x, y: (top + above) / 2)
            .entry(
                RailEntry.shot(from: split, to: 1, reduceMotion: reduceMotion),
                value: place.isArriving,
            )
        Rectangle()
            .fill(.pp(.rail))
            .frame(width: lineWidth, height: below - node.y)
            .position(x: node.x, y: (node.y + below) / 2)
            .entry(
                RailEntry.shot(from: 0, to: split, reduceMotion: reduceMotion),
                value: place.isLast,
            )
    }
}

/// Tells the rail whether the row is swiped open: its swipe slides it sideways, off the rail's
/// leading edge.
private struct SwipeReport: ViewModifier {
    @State private var isSwiped = false

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: Bool.self) { proxy in
                abs(proxy.frame(in: .named(RailDrag.space)).minX) > 0.5
            } action: { isSwiped = $0 }
            .preference(key: RailRowSwiped.self, value: isSwiped)
    }
}

/// Whether a row is swiped open, slid sideways off the rail's leading edge.
struct RailRowSwiped: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

/// A group's loop, each stretch of it drawn by the row above it, from its node down to the next
/// row's: a line beside the rail on its leading side, from the last row's node back up to the
/// first's, as a superset goes round, in the rail's own gray. It curves out of the last row's node
/// and into the first's on the corner of a continuous rounded rectangle, and runs straight up past
/// the rows between, which it leaves alone. Pointed heads on each stretch show the way up, placed
/// as every drawing of the loop places them (`LoopPen.headMiddles`); the line stops a little short
/// of each tip and picks up again beyond it with a round end, as a dashed line would. A stretch is
/// one row's, so its heads come from one measure of it, across the row's bottom edge too; the
/// next row draws over it, its node over the stretch's end. Each change of `flashes` flashes it
/// in `railJoin`, as a new node does, then it settles back to the rail's gray.
private struct GroupLoop: View {
    let node: CGPoint
    let height: CGFloat
    let link: RailLink
    let flashes: Int
    /// How far below the row's bottom the next row's node is: unknown, it is taken as this row's
    /// own.
    let nodeBelow: CGFloat?
    /// Whether the group ends at the next row, whose node the stretch curves into.
    let endsBelow: Bool
    /// Whether the heads ease to a new length's (`RailPlace.easesHeads`).
    let eases: Bool
    @ScaledLoopPen private var pen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How long the heads take to ease to a new level at Start and End.
    private static let headEase: TimeInterval = 0.3

    var body: some View {
        let (rest, joined) = (Color.pp(.rail), Color.pp(.railJoin))
        let run = run
        // Start and End change the row's height on every frame, faster than a head grows over
        // the stretch's length (`LoopPen.headMiddles`), so there the heads ease to the stretch's
        // own over a moment: a head arrives or leaves, and the others slide, over frames.
        let level = run.map { pen.headLevel(span: $0.height + $0.nodeBelow - $0.node.y) } ?? 1
        KeyframeAnimator(initialValue: 0.0, trigger: flashes) { joining in
            // A shape, not a canvas, so the stretch draws past the row's bottom edge.
            LoopStretch(run: run, pen: pen, level: level)
                .fill(rest.mix(with: joined, by: joining))
                .animation(
                    eases && !reduceMotion ? .smooth(duration: Self.headEase) : nil,
                    value: level,
                )
        } keyframes: { _ in
            RailEntry.groupFlash()
        }
        // Past the row's bottom edge it lies over the next row, whose touches it leaves alone.
        .allowsHitTesting(false)
    }

    /// The row's stretch of loop, from its node to the next row's: none on a group's last row.
    private var run: LoopStretch.Run? {
        guard link == .first || link == .middle else { return nil }
        return LoopStretch.Run(
            node: node,
            height: height,
            nodeBelow: nodeBelow ?? node.y,
            starts: link == .first,
            ends: endsBelow,
        )
    }
}

/// The line's width at the default text size: one value, so a new node pops from the line's tip.
let railLineWidth: CGFloat = 2

/// A node's diameter at the default text size.
let railNodeSize: CGFloat = 10

/// The current exercise's node's diameter at the default text size.
let currentNodeSize: CGFloat = 14

extension View {
    /// A row on a rail: its node in the rail column, then its content from the top, inset as the
    /// design has it, in a row at least as tall as two lines, so a one-line row keeps the rhythm
    /// of a two-line one.
    public func railRow() -> some View {
        modifier(RailRow())
    }
}

/// The current node's beat as a set logs that stays on its exercise (Dave, 2026-10-30): it
/// shrinks to half and fades to the rail's gray as the set logs, rests so, and pops back full
/// and green, with a bounce, as the progress line rolls.
struct SetBeat {
    var scale: Double
    /// How far the node is covered in the rail's gray.
    var gray: Double

    /// The node at rest, or held small and gray.
    init(held: Bool = false) {
        scale = held ? 0.5 : 1
        gray = held ? 1 : 0
    }

    /// How long the node takes to shrink gray as the set logs.
    static let holdDuration: TimeInterval = 0.2
    /// How long its gray takes to go as it pops back.
    static let grayBackDuration: TimeInterval = 0.12

    /// To held, or back from it, from wherever the node is drawn.
    static func scaleAnimation(held: Bool) -> Animation {
        // The pop back takes the spring's own settling time: cut at 0.4 s, it stopped 2 % large.
        held ? .easeInOut(duration: holdDuration) : .bouncy
    }

    static func grayAnimation(held: Bool) -> Animation {
        .easeInOut(duration: held ? holdDuration : grayBackDuration)
    }
}
