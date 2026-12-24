import SwiftUI

/// The words over the chart: what is picked out in it, else its title and `figures`, on one line
/// where they fit, else under the title, one to a line at the accessibility sizes. A name too long
/// to sit
/// beside its figures takes two lines, and where any of the workout's would, the heading always
/// has room for two, so it is one height whatever it says.
struct HeartRateHeading: View {
    var title = Self.usualTitle
    let figures: [String]
    /// The widest the figures get, whose room is there before they are.
    var room: [String] = []
    let marks: [HeartRateTrace.Mark]
    let exercises: [HeartRateTrace.Exercise]
    let picked: HeartRateTrace.Mark?
    let lit: HeartRateTrace.Exercise?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            // Unseen, for the tallest one's height.
            // A longer title comes with no figures, so it needs no room beside them.
            resting(room.isEmpty ? figures : room, under: Self.usualTitle)
                .hidden()
            // With no exercises, as in a workout still running, any set's.
            if exercises.isEmpty, let mark = marks.first {
                line(name(mark.name), detail: mark.detail)
                    .hidden()
            }
            ForEach(exercises) { exercise in
                line(name(exercise.name), detail: exercise.detail)
                    .hidden()
                // A set's figures are narrower, and leave the name wider.
                if let mark = marks.first(where: { $0.exercise == exercise.id }) {
                    line(name(mark.name), detail: mark.detail)
                        .hidden()
                }
            }
            if let picked {
                // A new view for each set, at once, to keep up with the finger: one kept showed
                // the next one's words in the last one's places for a frame.
                line(name(picked.name), detail: picked.detail)
                    .id(picked.id)
                    .transition(.identity)
            } else if let lit {
                line(name(lit.name), detail: lit.detail)
                    .id(lit.id)
                    .transition(.opacity)
            } else {
                resting(figures, under: title)
                    .transition(.opacity)
            }
        }
        .foregroundStyle(.pp(.textPrimary))
        .animation(reduceMotion || picked != nil ? nil : .fade, value: lit?.id)
        // Under a finger at once, whatever scrolls the list to its row.
        .transaction(value: picked?.id) { $0.animation = nil }
    }

    static let usualTitle = "Heart rate"

    private func resting(_ figures: [String], under title: String) -> some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        return HeadingLayout(isStacked: isStacked) {
            Text(title)
                .font(.ppPrimaryKey)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
            Text(AttributedString.monoNumbers(
                figures.joined(separator: isStacked ? "\n" : " · "),
                font: .ppCaptionNumber,
            ))
            .font(.ppCaption)
            .foregroundStyle(.pp(.textSecondary))
            .contentTransition(.opacity)
            .fixedSize(horizontal: false, vertical: true)
        }
        .animation(.fade, value: title)
        .animation(.fade, value: figures)
    }

    private func name(_ name: String) -> Text {
        Text(name).font(.ppRowTitle)
    }

    private func line(_ title: Text, detail: String) -> some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
        return layout {
            title
                // At the accessibility sizes the chart scrolls away with the page, which has room.
                // With no exercises to make room for, as in a workout still running, one line.
                .lineLimit(isStacked ? nil : exercises.isEmpty ? 1 : 2)
                // One longer than two lines, a little smaller rather than cut.
                .minimumScaleFactor(0.75)
            if !isStacked {
                Spacer(minLength: 0)
            }
            Text(AttributedString.monoNumbers(detail, font: .ppCaptionNumber))
                .font(.ppCaption)
                .foregroundStyle(.pp(.textSecondary))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .layoutPriority(1)
        }
    }
}

/// The title, and its figures trailing on its first baseline where both fit the width, else under
/// it.
private struct HeadingLayout: Layout {
    let isStacked: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let sizes = sizes(proposal.width, subviews)
        let widths = sizes.map(\.width)
        guard isUnder(proposal.width, subviews) else {
            let heights = sizes.map(\.height)
            return CGSize(
                width: proposal.width ?? widths.reduce(Spacing.sm, +),
                height: heights.max() ?? 0,
            )
        }
        let height = sizes.map(\.height).reduce(Spacing.xxs, +)
        return CGSize(width: proposal.width ?? widths.max() ?? 0, height: height)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let (title, figures) = (subviews[0], subviews[1])
        let offer = ProposedViewSize(width: bounds.width, height: nil)
        let titleSize = title.dimensions(in: offer)
        title.place(at: bounds.origin, proposal: offer)
        guard isUnder(bounds.width, subviews) else {
            let size = figures.dimensions(in: .unspecified)
            figures.place(
                at: CGPoint(
                    x: bounds.maxX - size.width,
                    y: bounds.minY + titleSize[.firstTextBaseline] - size[.firstTextBaseline],
                ),
                proposal: .unspecified,
            )
            return
        }
        figures.place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + titleSize.height + Spacing.xxs),
            proposal: offer,
        )
    }

    private func sizes(_ width: CGFloat?, _ subviews: Subviews) -> [CGSize] {
        subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
    }

    private func isUnder(_ width: CGFloat?, _ subviews: Subviews) -> Bool {
        let widths = subviews.map { $0.sizeThatFits(.unspecified).width }
        return widths[1] > 0 && (isStacked || widths.reduce(Spacing.sm, +) > width ?? .infinity)
    }
}
