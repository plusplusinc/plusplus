import SwiftUI

/// A row's detail line, its parts, "3 × 10 reps" and "50 lb", as `SpacedParts.text` sets them,
/// each a text of its own over a hidden copy of the whole line, which has the line's size and says
/// where each stands: given another subject in an animation, only the parts that read differently
/// roll, and the others stand still or move to their new place (`RollingLines`).
struct DetailLine: View {
    /// The sets and reps, then the weight, where there is one.
    let parts: [String]
    /// What the row is of, as `RowLabel`'s.
    var subject: String?
    let ink: ColorToken

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        PartsLayout(isStacked: dynamicTypeSize.isAccessibilitySize) {
            text(parts).hidden()
            RollingLines(subject: subject, text: parts.first ?? "") { text(parts.prefix(1)) }
            // The weight's place is kept where there is none, so one coming or going rolls in it:
            // the gap alone, a line's height, for what comes in to come up by.
            RollingLines(subject: subject, text: parts.dropFirst().first ?? "") {
                text(parts.count > 1 ? parts.dropFirst() : [SpacedParts.gap])
            }
            .layoutValue(key: IsBlank.self, value: parts.count < 2)
        }
    }

    private func text(_ parts: some Sequence<String>) -> some View {
        let line = SpacedParts.text(Array(parts), stacked: dynamicTypeSize.isAccessibilitySize)
        return Text(AttributedString.monoNumbers(line ?? "", font: .ppRowDetailNumber))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(ink))
    }

    private nonisolated struct IsBlank: LayoutValueKey {
        static let defaultValue = false
    }

    /// The whole line, then its two parts: the second at the line's end, or, where the line
    /// breaks, on its own under the first.
    private struct PartsLayout: Layout {
        let isStacked: Bool

        func sizeThatFits(
            proposal: ProposedViewSize,
            subviews: Subviews,
            cache _: inout (),
        ) -> CGSize {
            let whole = subviews[0].sizeThatFits(proposal)
            guard !subviews[2][IsBlank.self] else { return whole }
            let second = second(proposal, subviews)
            return CGSize(width: whole.width, height: max(whole.height, second.maxY))
        }

        func placeSubviews(
            in bounds: CGRect,
            proposal: ProposedViewSize,
            subviews: Subviews,
            cache _: inout (),
        ) {
            let second = second(proposal, subviews).origin
            for (index, origin) in [CGPoint.zero, .zero, second].enumerated() {
                subviews[index].place(
                    at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                    proposal: proposal,
                )
            }
        }

        private func second(_ proposal: ProposedViewSize, _ subviews: Subviews) -> CGRect {
            let sizes = subviews.map { $0.sizeThatFits(proposal) }
            let (whole, first, second) = (sizes[0], sizes[1], sizes[2])
            // Blank, it is the gap, which the whole line leaves out: where a weight would start.
            if subviews[2][IsBlank.self] {
                let start = isStacked
                    ? CGPoint(x: 0, y: first.height) : CGPoint(x: first.width + second.width, y: 0)
                return CGRect(origin: start, size: second)
            }
            if whole.height < second.height * 1.5 {
                return CGRect(origin: CGPoint(x: whole.width - second.width, y: 0), size: second)
            }
            // Under the first at the whole line's own spacing, a hair closer than two texts', or,
            // where the whole has it on the first's last line, past that.
            let under = whole.height - second.height
            let isShared = first.height - under > second.height / 2
            return CGRect(origin: CGPoint(x: 0, y: isShared ? first.height : under), size: second)
        }
    }
}
