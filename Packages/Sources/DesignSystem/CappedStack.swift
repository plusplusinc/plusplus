import SwiftUI

/// A column, top to bottom with no spacing, that fits in `height`, as Routine's page: each view
/// at its own height but the one marked `capped()`, which is as tall as it needs up to what the
/// others leave of `height`, so what follows it sits at the column's foot instead of past it.
/// Where that would leave it shorter than `minimum`, as at the largest text sizes, it is not
/// capped at all: the column runs past `height` at its full length, for whatever holds it to
/// scroll as one. With no `height` yet (0), nothing is capped.
public struct CappedStack: Layout {
    public var height: CGFloat
    public var minimum: CGFloat

    public init(height: CGFloat, minimum: CGFloat) {
        self.height = height
        self.minimum = minimum
    }

    /// How tall the capped view is: all it needs if that fits beside `others` in `height`, else
    /// what is left, unless that is under `minimum`, where it is all it needs again.
    nonisolated static func cappedHeight(
        needs ideal: CGFloat,
        others: CGFloat,
        height: CGFloat,
        minimum: CGFloat,
    ) -> CGFloat {
        let left = height - others
        guard height > 0, left >= minimum else { return ideal }
        return min(ideal, left)
    }

    private func heights(width: CGFloat?, subviews: Subviews) -> [CGFloat] {
        let natural = subviews.map {
            $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }
        guard let capped = subviews.firstIndex(where: { $0[IsCapped.self] }) else {
            return natural
        }
        var heights = natural
        heights[capped] = Self.cappedHeight(
            needs: natural[capped],
            others: natural.reduce(0, +) - natural[capped],
            height: height,
            minimum: minimum,
        )
        return heights
    }

    public func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) -> CGSize {
        let heights = heights(width: proposal.width, subviews: subviews)
        let width = proposal.width ?? subviews.map {
            $0.sizeThatFits(.unspecified).width
        }.max() ?? 0
        return CGSize(width: width, height: heights.reduce(0, +))
    }

    public func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        var top = bounds.minY
        for (subview, height) in zip(subviews, heights(width: bounds.width, subviews: subviews)) {
            subview.place(
                at: CGPoint(x: bounds.minX, y: top),
                proposal: ProposedViewSize(width: bounds.width, height: height),
            )
            top += height
        }
    }
}

private nonisolated struct IsCapped: LayoutValueKey {
    static let defaultValue = false
}

extension View {
    /// Marks the view a `CappedStack` caps.
    public func capped() -> some View {
        layoutValue(key: IsCapped.self, value: true)
    }
}

/// A column 400 tall whose middle, 20 rows in a scroll view, is capped unless what the rest
/// leaves it is under `minimum`.
private func previewColumn(minimum: CGFloat) -> some View {
    CappedStack(height: 400, minimum: minimum) {
        Text("Above").padding()
        ScrollView {
            VStack(spacing: Spacing.md) {
                ForEach(0 ..< 20) { Text("Row \($0)") }
            }
            .frame(maxWidth: .infinity)
        }
        .background(Color.pp(.well))
        .capped()
        Text("Below").padding()
    }
    .background(Color.pp(.background))
}

#Preview("Capped") {
    previewColumn(minimum: 90)
}

#Preview("Too little left, not capped") {
    ScrollView { previewColumn(minimum: 350) }
}
