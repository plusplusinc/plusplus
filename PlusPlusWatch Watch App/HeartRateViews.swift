import DesignSystem
import SwiftUI

/// The heart rate small, at the end of the set page's caption line: a red heart and the number,
/// in the caption's size, the number in the primary color. Wrist down the number goes gray as
/// the figures do, and the heart dims, still red. VoiceOver reads "Heart rate 124".
struct CaptionHeartRate: View {
    let beats: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Image(systemName: "heart.fill")
                .ppWatchFont(.caption)
                .imageScale(.small)
                .foregroundStyle(.red)
                .dimOpacity(up: 1, down: 0.5)
            Text(verbatim: beats)
                .ppWatchFont(.caption)
                .dimForeground(.pp(.textPrimary), dimmed: .pp(.textSecondary))
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Heart rate \(beats)"))
    }
}

/// Two settings of one text, wrapping in the width offered: the second, set closer, only where
/// it takes fewer lines than the first, else the first. For the set page's caption beside the
/// heart rate. The one not shown is placed far off the screen.
struct FewestLines: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        chosen(subviews, width: proposal.width).size
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let (index, _) = chosen(subviews, width: bounds.width)
        let wrapped = ProposedViewSize(width: bounds.width, height: nil)
        for (at, subview) in subviews.enumerated() {
            let point = at == index ? bounds.origin : CGPoint(x: -10000, y: bounds.minY)
            subview.place(at: point, proposal: wrapped)
        }
    }

    private func chosen(_ subviews: Subviews, width: CGFloat?) -> (index: Int, size: CGSize) {
        let wrapped = ProposedViewSize(width: width, height: nil)
        let sizes = subviews.map { $0.sizeThatFits(wrapped) }
        guard sizes.count == 2, sizes[1].height < sizes[0].height - 0.5 else {
            return (0, sizes.first ?? .zero)
        }
        return (1, sizes[1])
    }
}

/// The heart rate large, in the time page's middle: a red heart, the number in the figures'
/// mono face, smaller than the workout's time, and "bpm" small and gray beside it.
struct LargeHeartRate: View {
    let beats: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "heart.fill")
                .ppWatchFont(.title)
                .imageScale(.large)
                .foregroundStyle(.red)
                .dimOpacity(up: 1, down: 0.5)
            Text(verbatim: beats)
                // Seven tenths of the time's size, as drawn.
                .ppWatchFont(.time, scale: 0.7)
                .dimForeground(.pp(.textPrimary), dimmed: .pp(.textSecondary))
                .contentTransition(.numericText())
                .watchAnimation(WatchMotion.change, value: beats)
            Text("bpm")
                .ppWatchFont(.unit)
                .foregroundStyle(Color.pp(.textSecondary))
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Heart rate \(beats) beats a minute"))
    }
}

/// The time page's progress: one bar the set page's bars' height, filled purple by the share of
/// sets done over their gray, and the count under it, "5 of 13 sets", read to VoiceOver as one,
/// "5 of 13 sets done".
struct SetsDoneBar: View {
    let share: Double
    let count: String
    let spoken: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Capsule()
                .fill(Color.pp(.toDo))
                .frame(height: 3)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(Color.pp(.done))
                            .frame(width: proxy.size.width * share)
                    }
                }
                .watchAnimation(WatchMotion.change, value: share)
            Text(count)
                .ppWatchFont(.caption)
                .foregroundStyle(Color.pp(.textSecondary))
                .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}
