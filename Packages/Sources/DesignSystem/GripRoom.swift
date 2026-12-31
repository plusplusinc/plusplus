import SwiftUI

/// A row and, at its leading edge, the grip that says it moves (`DotGrip`), centered on the row's
/// height, with `Spacing.md` between. The grip has `shown` of its width, and the row the rest.
/// `shown` animates, so as the grip's room opens or closes the row is laid out afresh at its width
/// on every frame, its parts placed by one layout, not each moved from where it was to where it
/// ends on its own.
struct GripRoom: Layout {
    var shown: Double

    var animatableData: Double {
        get { shown }
        set { shown = newValue }
    }

    private func room(_ subviews: Subviews) -> CGFloat {
        (subviews[0].sizeThatFits(.unspecified).width + Spacing.md) * shown
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let room = room(subviews)
        let row = subviews[1].sizeThatFits(ProposedViewSize(
            width: proposal.width.map { max(0, $0 - room) },
            height: nil,
        ))
        let grip = subviews[0].sizeThatFits(.unspecified)
        return CGSize(
            width: proposal.width ?? row.width + room,
            height: max(row.height, grip.height),
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let room = room(subviews)
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.midY),
            anchor: .leading,
            proposal: .unspecified,
        )
        subviews[1].place(
            at: CGPoint(x: bounds.minX + room, y: bounds.midY),
            anchor: .leading,
            proposal: ProposedViewSize(width: max(0, bounds.width - room), height: nil),
        )
    }
}
