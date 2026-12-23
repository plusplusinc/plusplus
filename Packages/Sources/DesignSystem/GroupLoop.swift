import SwiftUI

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
///
/// A group done once, with one round, doesn't go back up, so its line has no heads: it only joins
/// the rows (Dave, 2026-12-23). As its rounds go from one to two the heads grow in where they
/// stand, the line opening for them, and going back they shrink away and it closes; with Reduce
/// Motion the one drawing crossfades to the other.
struct GroupLoop: View {
    let node: CGPoint
    let height: CGFloat
    let link: RailLink
    /// Whether the group goes round again, so its loop has heads.
    let repeats: Bool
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
            ZStack {
                // A shape, not a canvas, so the stretch draws past the row's bottom edge.
                LoopStretch(run: run, pen: pen, level: level, presence: repeats ? 1 : 0)
                    .fill(rest.mix(with: joined, by: joining))
                    // Innermost, so the heads still grow where the row's height changes with them.
                    .animation(reduceMotion ? nil : .tapChange, value: repeats)
                    .animation(
                        eases && !reduceMotion ? .smooth(duration: Self.headEase) : nil,
                        value: level,
                    )
                    .id(reduceMotion && repeats)
                    .transition(.opacity)
            }
            .animation(reduceMotion ? .fade : nil, value: repeats)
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
