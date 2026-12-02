import DesignSystem
import SwiftUI

/// The exercise's dot and name, or, through the rest before it, "next" in the dot's place. On a
/// screen tall enough for a second line (`WatchPage.nameLines(height:)`, the 46 and 49 mm), the
/// name takes one line where it fits at full size and two where it does not, cut short only past
/// two; elsewhere it keeps one line, shrinking and then cut short (the 40 mm SE). Beside the dot
/// it wraps there; a name too long for the line after "next" starts under it instead. The dot
/// centers on the name's first line, "next" sits on its baseline, the name takes its height
/// whatever the page offers, and the header's height holds through an exercise, its name being
/// one. Where the page's first line starts under the clock is the page's (`underClock()`).
struct ExerciseHeader: View {
    let name: String
    let dotColor: Color
    var isNext = false
    @Environment(\.watchNameLines) private var nameLines

    var body: some View {
        HeaderLine(spacing: isNext ? 5 : 6, wrapsUnder: isNext) {
            if isNext {
                Text("next")
                    .ppWatchFont(.caption)
                    .foregroundStyle(Color.pp(.textSecondary))
                    .fixedSize()
                    .transition(.opacity)
            } else {
                dot.transition(.opacity)
            }
            if nameLines > 1 {
                title.lineLimit(nameLines).fixedSize(horizontal: false, vertical: true)
            } else {
                title.lineLimit(1).minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var title: some View {
        Text(name)
            .ppWatchFont(.title)
            .foregroundStyle(Color.pp(.textPrimary))
    }

    /// A line of the title's height, holding the dot at its center, so the dot sits on the
    /// name's first line at any text size.
    private var dot: some View {
        Text(verbatim: " ")
            .ppWatchFont(.title)
            .hidden()
            .frame(width: 7)
            .overlay {
                Circle()
                    .fill(dotColor)
                    .frame(width: 7, height: 7)
            }
            .accessibilityHidden(true)
    }
}

/// The lead, a dot or "next", and the name after it, their first baselines aligned. With
/// `wrapsUnder`, a name too wide for the room after the lead starts under it, full width. One
/// layout either way, so the name keeps its identity and slides between the two.
private struct HeaderLine: Layout {
    let spacing: CGFloat
    let wrapsUnder: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let frames = frames(width: proposal.width, subviews: subviews)
        let width = proposal.width ?? frames.map(\.maxX).max() ?? 0
        return CGSize(width: width, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        for (subview, frame) in zip(subviews, frames(width: bounds.width, subviews: subviews)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size),
            )
        }
    }

    private func frames(width: CGFloat?, subviews: Subviews) -> [CGRect] {
        guard subviews.count == 2 else { return [] }
        let lead = subviews[0].dimensions(in: .unspecified)
        let room = width ?? .infinity
        let besideWidth = max(0, room - lead.width - spacing)
        let fullWidth = subviews[1].sizeThatFits(.unspecified).width
        if wrapsUnder, fullWidth > besideWidth {
            let title = subviews[1].dimensions(in: ProposedViewSize(width: room, height: nil))
            return [
                CGRect(x: 0, y: 0, width: lead.width, height: lead.height),
                CGRect(x: 0, y: lead.height, width: title.width, height: title.height),
            ]
        }
        let title = subviews[1].dimensions(in: ProposedViewSize(width: besideWidth, height: nil))
        let baseline = max(lead[.firstTextBaseline], title[.firstTextBaseline])
        return [
            CGRect(
                x: 0,
                y: baseline - lead[.firstTextBaseline],
                width: lead.width,
                height: lead.height,
            ),
            CGRect(
                x: lead.width + spacing,
                y: baseline - title[.firstTextBaseline],
                width: title.width,
                height: title.height,
            ),
        ]
    }
}
