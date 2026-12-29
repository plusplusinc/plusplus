import SwiftUI

/// Two views on one line, the second at the trailing edge, their first baselines level; where the
/// second doesn't fit there whole, it goes under the first, from the leading edge.
public struct BesideOrUnder: Layout {
    private let gap: CGFloat
    private let lineGap: CGFloat

    public init(gap: CGFloat = Spacing.sm, lineGap: CGFloat = Spacing.md) {
        self.gap = gap
        self.lineGap = lineGap
    }

    public func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) -> CGSize {
        let frames = frames(for: subviews, width: proposal.width)
        return CGSize(
            width: proposal.width ?? frames.map(\.maxX).max() ?? 0,
            height: frames.map(\.maxY).max() ?? 0,
        )
    }

    public func placeSubviews(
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

    private func frames(for subviews: Subviews, width: CGFloat?) -> [CGRect] {
        let room = ProposedViewSize(width: width, height: nil)
        guard let first = subviews.first?.dimensions(in: room) else { return [] }
        let firstSize = CGSize(width: first.width, height: first.height)
        guard subviews.count > 1 else { return [CGRect(origin: .zero, size: firstSize)] }
        let whole = subviews[1].dimensions(in: .unspecified)
        guard first.width + gap + whole.width <= width ?? .infinity else {
            return [
                CGRect(origin: .zero, size: firstSize),
                CGRect(
                    origin: CGPoint(x: 0, y: first.height + lineGap),
                    size: subviews[1].sizeThatFits(room),
                ),
            ]
        }
        let drop = first[.firstTextBaseline] - whole[.firstTextBaseline]
        return [
            CGRect(origin: CGPoint(x: 0, y: max(0, -drop)), size: firstSize),
            CGRect(
                x: (width ?? first.width + gap + whole.width) - whole.width,
                y: max(0, drop),
                width: whole.width,
                height: whole.height,
            ),
        ]
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.lg) {
        ForEach([["Dumbbells"], ["Dumbbells", "Kettlebell", "Barbell", "Bench"]], id: \.self) {
            let needs = $0
            BesideOrUnder {
                Text("2 of 9 sets").font(.ppRowDetail)
                Tags(needs)
            }
        }
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
