import SwiftUI

/// A line's name, number, and − and + keys. At `spread` 1 the name leads and the number sits
/// between the keys at the end; at 0 the keys alone fill the width, side by side, over both.
/// Stacked, for the accessibility sizes, the name goes over the rest. A fifth view is a side's
/// letter, in a column of its own before the keys.
struct StepLineLayout: Layout {
    var spread: CGFloat
    let columns: Columns
    let nameInset: CGFloat
    /// Whether the line has its set's name: the second of a set's two leaves it to the first.
    let hasName: Bool
    /// How far below this line the one the name is centered beside with it goes; 0 for one alone.
    let nameDrop: CGFloat

    /// Where a line's keys and number stand once they are apart.
    struct Columns: Equatable {
        /// A number's room between its keys, at most what the width leaves it.
        let valueWidth: CGFloat
        /// The name's room before the keys, unless it is stacked over them.
        let nameWidth: CGFloat
        /// A side's letter's room before the keys, of `nameWidth` unless stacked; 0 in a card with
        /// no sides.
        var sideWidth: CGFloat = 0
        /// The name over the keys, which start at the line's leading edge, not its end.
        let isStacked: Bool

        /// A key's width with room to spare, and the least it narrows to at the larger text sizes:
        /// its glyph's at the largest.
        static let keyWidths: ClosedRange<CGFloat> = 60 ... 76
        /// The most with sides, whose letters take the rest.
        private static let widestWithSides: CGFloat = 70

        /// Each key's width in a line `width` wide: what the number and the name leave.
        func keyWidth(in width: CGFloat) -> CGFloat {
            let left = (width - valueWidth - (isStacked ? sideWidth : nameWidth)) / 2
            let widest = sideWidth > 0 ? Self.widestWithSides : Self.keyWidths.upperBound
            return min(max(left, Self.keyWidths.lowerBound), widest)
        }

        /// Where the − and the + keys start, in a line `width` wide.
        func keys(in width: CGFloat) -> (minus: CGFloat, plus: CGFloat) {
            let key = keyWidth(in: width)
            let room = width - key * 2 - (isStacked ? sideWidth : 0)
            let apart = key + max(0, min(valueWidth, room))
            let minus = isStacked ? sideWidth : width - key - apart
            return (minus, minus + apart)
        }

        /// The key whose column holds `x` in a line `width` wide.
        func key(at x: CGFloat, width: CGFloat) -> StepKey? {
            let (minus, plus) = keys(in: width)
            let key = keyWidth(in: width)
            if (minus ... minus + key).contains(x) { return .decrease }
            return (plus ... plus + key).contains(x) ? .increase : nil
        }
    }

    private func nameHeight(_ subviews: Subviews) -> CGFloat {
        guard columns.isStacked, hasName else { return 0 }
        return (subviews[0].sizeThatFits(.unspecified).height + Spacing.xs) * spread
    }

    private func lineHeight(_ subviews: Subviews) -> CGFloat {
        subviews[2].sizeThatFits(.init(width: Columns.keyWidths.upperBound, height: nil)).height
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
        let keyWidth = columns.keyWidth(in: bounds.width)
        let height = lineHeight(subviews)
        let width = between((bounds.width - Spacing.sm) / 2, keyWidth)
        let minus = between(0, apart.minus)
        let plus = between(bounds.width - width, apart.plus)
        let middle = bounds.minY + nameHeight(subviews) + height / 2
        subviews[0].place(
            at: CGPoint(
                x: bounds.minX + nameInset,
                y: columns.isStacked ? bounds.minY : middle + nameDrop / 2,
            ),
            anchor: columns.isStacked ? .topLeading : .leading,
            proposal: .init(
                width: (columns.isStacked ? bounds.width : apart.minus - columns.sideWidth)
                    - nameInset,
                height: columns.isStacked ? nil : height + nameDrop,
            ),
        )
        if subviews.count > 4 {
            subviews[4].place(
                at: CGPoint(x: bounds.minX + apart.minus - columns.sideWidth / 2, y: middle),
                anchor: .center,
                proposal: .init(width: columns.sideWidth, height: height),
            )
        }
        subviews[1].place(
            at: CGPoint(x: bounds.minX + (minus + width + plus) / 2, y: middle),
            anchor: .center,
            proposal: .init(width: apart.plus - apart.minus - keyWidth, height: height),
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
