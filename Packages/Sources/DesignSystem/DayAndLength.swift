import SwiftUI

/// A workout's day and, right after it, how long the workout takes or took, "35 min", quiet, on
/// the day's baseline: under its name on the workout screen, whose day is a button (`NextMenu`),
/// and on a finished one, whose day is `FinishedDay`. At the accessibility sizes the length goes
/// under the day, so neither is cut. `isGoing` fades the length out in the first part of a turn,
/// where the day stays and becomes another's (`FinishedHead`).
public struct DayAndLength<Day: View>: View {
    private let length: String?
    private let isGoing: Bool
    private let day: Day
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(length: String?, isGoing: Bool = false, @ViewBuilder day: () -> Day) {
        self.length = length
        self.isGoing = isGoing
        self.day = day()
    }

    public var body: some View {
        layout {
            day
            if let length {
                Text(AttributedString.monoNumbers(length, font: .ppRowDetailNumber))
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
                    .fixedSize()
                    .modifier(Ramp(isGoing ? 1 : 0, from: 0.3, to: 0))
                    .accessibilityShown(!isGoing)
                    .transition(.opacity.animation(.fade))
            }
        }
    }

    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
    }
}

/// Two views on one line, the second at the trailing edge, their first baselines level; where the
/// second doesn't fit there whole, it goes under the first, from the leading edge.
public struct BesideOrUnder: Layout {
    private let gap: CGFloat
    private let lineGap: CGFloat

    public init(gap: CGFloat = Spacing.sm, lineGap: CGFloat = Spacing.md) {
        self.gap = gap
        self.lineGap = lineGap
    }

    public func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) -> CGSize {
        let frames = frames(for: subviews, width: proposal.width)
        return CGSize(
            width: proposal.width ?? frames.map(\.maxX).max() ?? 0,
            height: frames.map(\.maxY).max() ?? 0,
        )
    }

    public func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        for (subview, frame) in zip(subviews, frames(for: subviews, width: bounds.width)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size),
            )
        }
    }

    private func frames(for subviews: Subviews, width: CGFloat?) -> [CGRect] {
        let room = ProposedViewSize(width: width, height: nil)
        guard let first = subviews.first?.dimensions(in: room) else { return [] }
        let firstSize = CGSize(width: first.width, height: first.height)
        guard subviews.count > 1 else { return [CGRect(origin: .zero, size: firstSize)] }
        let whole = subviews[1].dimensions(in: .unspecified)
        guard first.width + gap + whole.width <= width ?? .infinity else {
            return [
                CGRect(origin: .zero, size: firstSize),
                CGRect(
                    origin: CGPoint(x: 0, y: first.height + lineGap),
                    size: subviews[1].sizeThatFits(room),
                ),
            ]
        }
        let drop = first[.firstTextBaseline] - whole[.firstTextBaseline]
        return [
            CGRect(origin: CGPoint(x: 0, y: max(0, -drop)), size: firstSize),
            CGRect(
                x: (width ?? first.width + gap + whole.width) - whole.width,
                y: max(0, drop),
                width: whole.width,
                height: whole.height,
            ),
        ]
    }
}

#if os(iOS)
#Preview {
    VStack(alignment: .leading, spacing: Spacing.lg) {
        ForEach(["Thu, Dec 24", "Today"], id: \.self) { day in
            DayAndLength(length: "42 min") { FinishedDay(day: day, spoken: "") }
        }
        BesideOrUnder {
            DayAndLength(length: "42 min") { FinishedDay(day: "Thu, Dec 24", spoken: "") }
            Tags(["Dumbbells", "Bench"])
        }
        BesideOrUnder {
            DayAndLength(length: "42 min") { FinishedDay(day: "Thu, Dec 24", spoken: "") }
            Tags(["Dumbbells", "Kettlebell", "Barbell", "Bench"])
        }
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
#endif
