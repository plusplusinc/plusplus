import SwiftUI

/// What is under a finished workout's name: nothing, its day being in the bar and its length in the
/// day's menu, or by the day with no menu. As the page turns into the workout (`isPlan`), what the
/// workout has there, `plan`, fades in as its room opens; and back again.
public struct FinishedHead<Plan: View>: View {
    private let isPlan: Bool
    private let plan: Plan

    public init(isPlan: Bool, @ViewBuilder plan: () -> Plan) {
        self.isPlan = isPlan
        self.plan = plan()
    }

    public var body: some View {
        FinishedHeadLayout(turned: isPlan ? 1 : 0) {
            VStack(alignment: .leading, spacing: 0) { plan }
                .modifier(Ramp(isPlan ? 1 : 0, from: 0.55, to: 1))
                .allowsHitTesting(false)
                .accessibilityShown(isPlan)
        }
    }
}

/// As tall as the workout's line once `turned`, and no height before.
private struct FinishedHeadLayout: Layout {
    var turned: CGFloat

    var animatableData: CGFloat {
        get { turned }
        set { turned = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let offer = ProposedViewSize(width: proposal.width, height: nil)
        let height = subviews.first?.sizeThatFits(offer).height ?? 0
        return CGSize(width: proposal.width ?? 0, height: height * turned)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        subviews.first?.place(
            at: bounds.origin,
            proposal: .init(width: bounds.width, height: nil),
        )
    }
}

#if os(iOS)
#Preview {
    @Previewable @State var isPlan = false
    VStack(alignment: .leading, spacing: 0) {
        Button("Turn") { withAnimation(FinishedMotion.turn) { isPlan.toggle() } }
        FinishedHead(isPlan: isPlan) { Tags(["Dumbbells", "Bench"]) }
    }
    .padding()
    .background(Color.pp(.background))
}
#endif
