import SwiftUI

/// Lays its subviews out in rows, starting a new row when the next one won't fit. With
/// `endsTrailing`, each row ends at the trailing edge. Its first text baseline is its first
/// subview's, so a line beside it sits level with its first row.
struct FlowLayout: Layout {
    var spacing: CGFloat
    var endsTrailing = false

    func explicitAlignment(
        of guide: VerticalAlignment,
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) -> CGFloat? {
        guard guide == .firstTextBaseline, let first = subviews.first else { return nil }
        let width = ProposedViewSize(width: proposal.width, height: nil)
        return bounds.minY + first.dimensions(in: width)[.firstTextBaseline]
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let frames = frames(for: subviews, width: proposal.width ?? .infinity)
        let width = frames.map(\.maxX).max() ?? 0
        let height = frames.map(\.maxY).max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        for (subview, frame) in zip(subviews, frames(for: subviews, width: bounds.width)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size),
            )
        }
    }

    private func frames(for subviews: Subviews, width: CGFloat) -> [CGRect] {
        var frames: [CGRect] = []
        var origin = CGPoint.zero
        var rowHeight: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
            size.width = min(size.width, width)
            if origin.x > 0, origin.x + size.width > width {
                origin = CGPoint(x: 0, y: origin.y + rowHeight + spacing)
                rowHeight = 0
            }
            frames.append(CGRect(origin: origin, size: size))
            origin.x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        guard endsTrailing else { return frames }
        // Each row slid over so its last subview ends where the widest row does, or at the
        // width given.
        let end = width.isFinite ? width : frames.map(\.maxX).max() ?? 0
        let rowEnds = Dictionary(grouping: frames, by: \.minY)
            .mapValues { $0.map(\.maxX).max() ?? 0 }
        return frames.map { $0.offsetBy(dx: end - (rowEnds[$0.minY] ?? end), dy: 0) }
    }
}
