import SwiftUI

/// A text whose lines, when it wraps, come out about the same length, as CSS's
/// `text-wrap: balance` does: SwiftUI's `Text` has no such setting, and fills each line before
/// starting the next. It is laid out at the narrowest width that keeps its number of lines; the
/// lines are the system's own at every width tried, and nothing here works out a wrap.
///
/// Takes the text to show, and a copy of it to measure, with the same font and no line limit or
/// shrinking: a text held to its line limit keeps its height however narrow it gets, so only
/// the copy shows where another line begins. A text that doesn't fit its limit whole, and so
/// shrinks or is cut, is left the width it was offered.
public struct BalancedLines: Layout {
    public init() { }

    public func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) -> CGSize {
        guard let shown = subviews.first else { return .zero }
        let offered = shown.sizeThatFits(proposal)
        guard let width = balancedWidth(for: offered, proposal: proposal, subviews: subviews)
        else { return offered }
        return CGSize(width: width, height: offered.height)
    }

    public func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        for subview in subviews {
            subview.place(
                at: CGPoint(x: bounds.midX, y: bounds.midY),
                anchor: .center,
                proposal: ProposedViewSize(bounds.size),
            )
        }
    }

    /// The narrowest width that keeps the lines the text has at the size `offered`, or nil
    /// where the text shown doesn't fit whole there.
    private func balancedWidth(
        for offered: CGSize,
        proposal: ProposedViewSize,
        subviews: Subviews,
    ) -> CGFloat? {
        guard subviews.count > 1 else { return nil }
        let measure = { (width: CGFloat) in
            subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil))
        }
        let whole = measure(proposal.width ?? offered.width)
        guard abs(whole.height - offered.height) < Self.sameHeight else { return nil }
        var narrowest = offered.width
        var tooNarrow = 0.0
        while narrowest - tooNarrow > Self.step {
            let width = ((narrowest + tooNarrow) / 2).rounded(.up)
            let size = measure(width)
            if abs(size.height - whole.height) < Self.sameHeight, size.width <= width {
                narrowest = width
            } else {
                tooNarrow = width
            }
        }
        return narrowest
    }

    /// How close the search comes to the narrowest width, in points.
    private static let step = 1.0
    /// Heights closer than this are the same number of lines.
    private static let sameHeight = 0.5
}

#Preview {
    let names = ["Leg day", "Stretch and strength", "Upper body push and pull day"]
    VStack(spacing: Spacing.lg) {
        ForEach(names, id: \.self) { name in
            BalancedLines {
                Text(name)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Text(name)
                    .hidden()
            }
            .font(.ppInlineTitle)
            .frame(width: 180)
        }
    }
    .padding()
}
