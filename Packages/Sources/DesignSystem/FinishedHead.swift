import SwiftUI

/// What is under a finished workout's name: its day and length, and on a line of its own when the
/// workout is up next (`NextUpButton`). As the page turns into the workout (`isPlan`), that goes
/// up to where the workout's own button is, the day fades from its way, and what the workout has
/// beside and under its button, `plan`, fades in around it; and back again.
public struct FinishedHead<Day: View, Next: View, Plan: View>: View {
    private let isPlan: Bool
    private let day: Day
    private let next: Next
    private let plan: Plan

    /// `plan` is the workout's own line with its button left out, its room kept.
    public init(
        isPlan: Bool,
        @ViewBuilder day: () -> Day,
        @ViewBuilder next: () -> Next,
        @ViewBuilder plan: () -> Plan,
    ) {
        self.isPlan = isPlan
        self.day = day()
        self.next = next()
        self.plan = plan()
    }

    public var body: some View {
        FinishedHeadLayout(turned: isPlan ? 1 : 0) {
            VStack(alignment: .leading, spacing: 0) { day }
                .modifier(Ramp(isPlan ? 1 : 0, from: 0.3, to: 0))
                .accessibilityShown(!isPlan)
            VStack(alignment: .leading, spacing: 0) { plan }
                .modifier(Ramp(isPlan ? 1 : 0, from: 0.55, to: 1))
                .allowsHitTesting(false)
                .accessibilityShown(isPlan)
            VStack(alignment: .leading, spacing: 0) { next }
        }
    }
}

/// The day, the workout's line over it, and the button, under the day or, `turned`, in the line.
private struct FinishedHeadLayout: Layout {
    var turned: CGFloat

    var animatableData: CGFloat {
        get { turned }
        set { turned = newValue }
    }

    private static let gap = Spacing.sm

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let heights = heights(proposal.width, subviews)
        let under = heights.next > 0 ? Self.gap + heights.next : 0
        return CGSize(
            width: proposal.width ?? 0,
            height: mix(heights.day + under, heights.plan),
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let offer = ProposedViewSize(width: bounds.width, height: nil)
        let nextY = mix(heights(bounds.width, subviews).day + Self.gap, 0)
        for (subview, y) in zip(subviews, [0, 0, nextY]) {
            subview.place(at: CGPoint(x: bounds.minX, y: bounds.minY + y), proposal: offer)
        }
    }

    private func mix(_ done: CGFloat, _ plan: CGFloat) -> CGFloat {
        done + (plan - done) * turned
    }

    private struct Heights {
        let day: CGFloat
        let plan: CGFloat
        let next: CGFloat
    }

    private func heights(_ width: CGFloat?, _ subviews: Subviews) -> Heights {
        let heights = subviews.map { $0.sizeThatFits(.init(width: width, height: nil)).height }
        return Heights(day: heights[0], plan: heights[1], next: heights[2])
    }
}

#if os(iOS)
#Preview {
    @Previewable @State var isPlan = false
    FinishedHead(isPlan: isPlan) {
        DayAndLength(length: "42 min") { FinishedDay(day: "Thu, Dec 24", spoken: "") }
    } next: {
        NextUpButton(.coming("Thursday"), spoken: "", opensMenu: isPlan) {
            withAnimation(FinishedMotion.turn) { isPlan.toggle() }
        }
    } plan: {
        Tags(["Dumbbells", "Bench"])
    }
    .padding()
    .background(Color.pp(.background))
}
#endif
