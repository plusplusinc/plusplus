import DesignSystem
import SwiftUI

/// A section's name as it starts, where the exercise's words are (`SetPage`): as large as shows
/// it whole in the room between the clock and the count, wrapping between words and never
/// through one. Too long even at the smallest size, it is cut short. VoiceOver is told it
/// instead (`SetPage.showsOpening`), so it is heard once.
struct SectionName: View {
    let name: String

    /// The shares of its full size tried, largest first: from 32 points to 11, which holds a long
    /// name whole on the smallest Watch at the largest text size.
    private static let steps: [CGFloat] = [
        1, 0.94, 0.88, 0.81, 0.75, 0.69, 0.63, 0.56, 0.5, 0.44, 0.39, 0.34,
    ]

    var body: some View {
        ViewThatFits(in: .vertical) {
            ForEach(Self.steps, id: \.self) { step in
                WholeWords {
                    Text(name)
                    ForEach(words.indices, id: \.self) { Text(words[$0]).hidden() }
                }
                .ppWatchFont(.sectionName, scale: step)
            }
            Text(name)
                .ppWatchFont(.sectionName, scale: Self.steps.last ?? 1)
        }
        .foregroundStyle(Color.pp(.textPrimary))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }

    private var words: [Substring] {
        name.split(whereSeparator: \.isWhitespace)
    }
}

/// The first view, a text, at the width offered. Where one of its words, the other views, is
/// wider than that and would break in two, it says it is taller than any room, so
/// `ViewThatFits` goes on to a smaller size.
private struct WholeWords: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        guard let text = subviews.first else { return .zero }
        let size = text.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        let widest = subviews.dropFirst().map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        guard let width = proposal.width, widest > width else { return size }
        return CGSize(width: size.width, height: 10000)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let offered = ProposedViewSize(width: bounds.width, height: nil)
        for view in subviews {
            view.place(at: bounds.origin, proposal: offered)
        }
    }
}
