import SwiftUI

/// What is under a finished workout's name: its day and length. As the page turns into the
/// workout (`isPlan`), the day becomes the workout's own button where it is (`FinishedDay`), the
/// length fades from beside it, and what the workout has beside and under its button, `plan`,
/// fades in around it; and back again.
public struct FinishedHead<Day: View, Plan: View>: View {
    private let isPlan: Bool
    private let day: Day
    private let plan: Plan

    /// `plan` is the workout's own line with its button left out, its room kept.
    public init(isPlan: Bool, @ViewBuilder day: () -> Day, @ViewBuilder plan: () -> Plan) {
        self.isPlan = isPlan
        self.day = day()
        self.plan = plan()
    }

    public var body: some View {
        FinishedHeadLayout(turned: isPlan ? 1 : 0) {
            VStack(alignment: .leading, spacing: 0) { plan }
                .modifier(Ramp(isPlan ? 1 : 0, from: 0.55, to: 1))
                .allowsHitTesting(false)
                .accessibilityShown(isPlan)
            VStack(alignment: .leading, spacing: 0) { day }
        }
    }
}

/// The workout's line and the day over it, both from the top, as tall as the day or, `turned`, as
/// the line.
private struct FinishedHeadLayout: Layout {
    var turned: CGFloat

    var animatableData: CGFloat {
        get { turned }
        set { turned = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let offer = ProposedViewSize(width: proposal.width, height: nil)
        let heights = subviews.map { $0.sizeThatFits(offer).height }
        return CGSize(
            width: proposal.width ?? 0,
            height: heights[1] + (heights[0] - heights[1]) * turned,
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        for subview in subviews {
            subview.place(at: bounds.origin, proposal: .init(width: bounds.width, height: nil))
        }
    }
}

#if os(iOS)
#Preview {
    @Previewable @State var isPlan = false
    FinishedHead(isPlan: isPlan) {
        DayAndLength(length: "42 min", isGoing: isPlan) {
            FinishedDay(
                day: "Thu, Dec 24",
                spoken: "",
                turnsTo: isPlan ? .coming("Thursday") : nil,
                menu: WorkoutMenu(showing: .log(UUID()), next: .coming("Thursday"), openWorkout: {
                    withAnimation(FinishedMotion.turn) { isPlan.toggle() }
                }),
            )
        }
    } plan: {
        Tags(["Dumbbells", "Bench"])
    }
    .padding()
    .background(Color.pp(.background))
}
#endif
