import SwiftUI

/// A row's content inset above and below as the design has it, at least as tall as two lines, so
/// a one-line row keeps the rhythm of a two-line one.
struct RailRowContentFrame: ViewModifier {
    @ScaledMetric(relativeTo: .body) private var minHeight = railRowMinHeight

    func body(content: Content) -> some View {
        content
            .environment(\.restingLabelFloor, minHeight - RailRowMetrics.verticalInset * 2)
            .padding(.vertical, RailRowMetrics.verticalInset)
            .frame(minHeight: minHeight, alignment: .top)
    }
}

/// A resting row's least height at the default text size, as tall as two lines.
nonisolated let railRowMinHeight: CGFloat = 64

extension EnvironmentValues {
    /// The height a row's content stands at, at least, between its insets: a label growing from
    /// a row grows from there, as the row does, so its growth moves the rows below from its
    /// start, and a label shrinking back reaches it as its growth ends, not before.
    @Entry var restingLabelFloor: CGFloat = 0
}

/// A row's node column and its content, its two children, laid out by `RailRowLayout` for the
/// current text size and the card the row is in (`RailPlace.inset`).
struct RailColumns<Content: View>: View {
    @ViewBuilder let content: Content
    @ScaledMetric(relativeTo: .body) private var nodeSize = railNodeSize
    @Environment(\.railPlace.inset) private var inset
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At the accessibility sizes the longest words just fit a row: a card's inset broke them,
        // so the content takes it back where the row has room to spare, after it.
        RailRowLayout(nodeSize: nodeSize, regained: typeSize.isAccessibilitySize ? inset * 2 : 0) {
            content
        }
    }
}

/// A row's node column and its content side by side, the column's baseline where the content puts
/// it (`railNodeBaseline`: its first line's baseline, unless a grown name raises it), the content
/// ending as far in from the row's trailing edge as the node's edge is from its leading one: the
/// lifted card is centered on the row. The inset is worked out here, in the pass that sizes the
/// row, from the column's width; read from the node after layout, it narrowed the content a pass
/// later, and the row, grown taller, was laid out twice in a frame.
struct RailRowLayout: Layout {
    /// The node's diameter, at the current text size.
    var nodeSize: CGFloat
    /// How much of the inset after the content the content takes instead.
    var regained: CGFloat = 0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        frames(proposal, subviews).size
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let frames = frames(proposal, subviews)
        // Offered what each was measured at, so neither is measured again.
        let placed = [(frames.column, ProposedViewSize.unspecified), (frames.content, frames.offer)]
        for (subview, (frame, offer)) in zip(subviews, placed) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: offer,
            )
        }
    }

    /// Where the column and the content go in the row, and the row's size: as an `HStack` with
    /// no spacing aligned on `.firstTextBaseline` places them, the content's line read from
    /// `railNodeBaseline`, and the content offered the width the column and the trailing inset
    /// leave.
    private func frames(
        _ proposal: ProposedViewSize,
        _ subviews: Subviews,
    ) -> Frames {
        guard subviews.count == 2 else {
            assertionFailure("A rail row lays out its node column and its content, nothing else")
            return Frames(column: .zero, content: .zero, offer: .zero, size: .zero)
        }
        let column = subviews[0].dimensions(in: .unspecified)
        // The node's leading edge: the room before the column, then half of what the node leaves
        // of the rest.
        let nodeInset = railColumnLead + (column.width - railColumnLead - nodeSize) / 2
        let inset = max(nodeInset - regained, 0)
        let offer = ProposedViewSize(
            width: proposal.width.map { max($0 - column.width - inset, 0) },
            height: proposal.height,
        )
        let content = subviews[1].dimensions(in: offer)
        let line = max(column[.firstTextBaseline], content[.railNodeBaseline])
        let columnTop = line - column[.firstTextBaseline]
        let contentTop = line - content[.railNodeBaseline]
        return Frames(
            column: CGRect(x: 0, y: columnTop, width: column.width, height: column.height),
            content: CGRect(
                x: column.width,
                y: contentTop,
                width: content.width,
                height: content.height,
            ),
            offer: offer,
            size: CGSize(
                width: column.width + content.width + inset,
                height: max(columnTop + column.height, contentTop + content.height),
            ),
        )
    }

    private struct Frames {
        var column: CGRect
        var content: CGRect
        /// What the content was offered.
        var offer: ProposedViewSize
        var size: CGSize
    }
}
