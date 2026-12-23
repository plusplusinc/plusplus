import SwiftUI

/// A line's name, number, and − and + keys. At `spread` 1 the name leads and the number sits
/// between the keys at the end; at 0 the keys alone fill the width, side by side, over both.
/// Stacked, for the accessibility sizes, the name goes over the rest.
struct StepLineLayout: Layout {
    var spread: CGFloat
    let columns: Columns
    let nameInset: CGFloat

    /// Where a line's keys and number stand once they are apart.
    struct Columns: Equatable {
        /// A number's room between its keys, at most what the width leaves it.
        let valueWidth: CGFloat
        /// The name over the keys, which start at the line's leading edge, not its end.
        let isStacked: Bool

        static let keyWidth: CGFloat = 76

        /// Where the − and the + keys start, in a line `width` wide.
        func keys(in width: CGFloat) -> (minus: CGFloat, plus: CGFloat) {
            let apart = Self.keyWidth + max(0, min(valueWidth, width - Self.keyWidth * 2))
            let minus = isStacked ? 0 : width - Self.keyWidth - apart
            return (minus, minus + apart)
        }

        /// The key whose column holds `x` in a line `width` wide.
        func key(at x: CGFloat, width: CGFloat) -> StepKey? {
            let (minus, plus) = keys(in: width)
            if (minus ... minus + Self.keyWidth).contains(x) { return .decrease }
            return (plus ... plus + Self.keyWidth).contains(x) ? .increase : nil
        }
    }

    private func nameHeight(_ subviews: Subviews) -> CGFloat {
        guard columns.isStacked else { return 0 }
        return (subviews[0].sizeThatFits(.unspecified).height + Spacing.xs) * spread
    }

    private func lineHeight(_ subviews: Subviews) -> CGFloat {
        subviews[2].sizeThatFits(.init(width: Columns.keyWidth, height: nil)).height
    }

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) -> CGSize {
        CGSize(
            width: proposal.replacingUnspecifiedDimensions().width,
            height: nameHeight(subviews) + lineHeight(subviews),
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        func between(_ constant: CGFloat, _ variable: CGFloat) -> CGFloat {
            constant + (variable - constant) * spread
        }
        let apart = columns.keys(in: bounds.width)
        let height = lineHeight(subviews)
        let width = between((bounds.width - Spacing.sm) / 2, Columns.keyWidth)
        let minus = between(0, apart.minus)
        let plus = between(bounds.width - width, apart.plus)
        let middle = bounds.minY + nameHeight(subviews) + height / 2
        subviews[0].place(
            at: CGPoint(
                x: bounds.minX + nameInset,
                y: columns.isStacked ? bounds.minY : middle,
            ),
            anchor: columns.isStacked ? .topLeading : .leading,
            proposal: .init(
                width: (columns.isStacked ? bounds.width : apart.minus) - nameInset,
                height: nil,
            ),
        )
        subviews[1].place(
            at: CGPoint(x: bounds.minX + (minus + width + plus) / 2, y: middle),
            anchor: .center,
            proposal: .init(width: apart.plus - apart.minus - Columns.keyWidth, height: height),
        )
        for (key, x) in [(subviews[2], minus), (subviews[3], plus)] {
            key.place(
                at: CGPoint(x: bounds.minX + x, y: middle),
                anchor: .leading,
                proposal: .init(width: width, height: height),
            )
        }
    }
}
