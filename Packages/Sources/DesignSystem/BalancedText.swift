import SwiftUI

/// A centered text whose lines, when it wraps, come out about the same length, as CSS's
/// `text-wrap: balance` does: SwiftUI's `Text` has no such setting, and fills each line before
/// starting the next. It is laid out at the narrowest width that keeps its number of lines; the
/// lines are the system's own at every width tried, and nothing here works out a wrap.
///
/// It takes the height of its lines, up to `lineLimit` of them. A text that doesn't fit the
/// limit whole shrinks as far as `minimumScaleFactor`, then is cut, at the width it was offered.
///
/// It asks for no more than `maxWidth`, however much it is offered: a bar centers a title only
/// where all it asks for fits between its buttons.
public struct BalancedText: View {
    private let string: String
    private let lineLimit: Int
    private let minimumScaleFactor: CGFloat
    private let maxWidth: CGFloat?

    public init(
        _ string: String,
        lineLimit: Int,
        minimumScaleFactor: CGFloat = 1,
        maxWidth: CGFloat? = nil,
    ) {
        self.string = string
        self.lineLimit = lineLimit
        self.minimumScaleFactor = minimumScaleFactor
        self.maxWidth = maxWidth
    }

    public var body: some View {
        BalancedLines(maxWidth: maxWidth) {
            Text(string)
                .lineLimit(lineLimit)
                .minimumScaleFactor(minimumScaleFactor)
                .multilineTextAlignment(.center)
            // The copy the layout measures: a text held to its line limit keeps its height
            // however narrow it gets, so only one without a limit shows where a line begins. No
            // limit set here, whatever one is set around this view.
            Text(string)
                .lineLimit(nil)
                .hidden()
        }
        // Its lines' own height, where a bar offers one line's.
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Sizes the text shown, its first view, to the narrowest width at which the copy, its second,
/// keeps the lines it has at the width offered.
private struct BalancedLines: Layout {
    let maxWidth: CGFloat?

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) -> CGSize {
        var proposal = proposal
        if let maxWidth {
            proposal.width = min(proposal.width ?? maxWidth, maxWidth)
        }
        let offered = subviews[0].sizeThatFits(proposal)
        let width = balancedWidth(within: offered, proposal: proposal, copy: subviews[1])
        return CGSize(width: width, height: offered.height)
    }

    func placeSubviews(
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

    private func balancedWidth(
        within offered: CGSize,
        proposal: ProposedViewSize,
        copy: LayoutSubview,
    ) -> CGFloat {
        let height = { (width: CGFloat?) in
            copy.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }
        let whole = height(proposal.width ?? offered.width)
        // Shrunk or cut, the text shown doesn't hold the copy's lines; on one line, it is
        // already as narrow as it gets.
        guard abs(whole - offered.height) < Self.sameHeight, height(nil) < whole - Self.sameHeight
        else { return offered.width }
        var narrowest = offered.width
        var tooNarrow = 0.0
        while narrowest - tooNarrow > Self.step {
            let width = ((narrowest + tooNarrow) / 2).rounded(.up)
            if abs(height(width) - whole) < Self.sameHeight {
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
            BalancedText(name, lineLimit: 2)
                .font(.ppInlineTitle)
                .frame(width: 180)
        }
    }
    .padding()
}
