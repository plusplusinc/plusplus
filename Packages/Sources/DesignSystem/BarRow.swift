import SwiftUI

/// The bar's middle, all the room its buttons leave: the workout's name, then its day and length
/// (`BarDay`), which trade places as the list scrolls. The name is centered on the screen, not
/// in the room, whose two sides differ, as far as the room lets it. The day ends beside the last
/// button as that is at rest, so one growing in its place, as ••• does into a workout's time,
/// doesn't push the day aside while it fades.
public struct BarRow: Layout {
    private let screenWidth: CGFloat
    private let trailing: CGFloat?
    private let roomAtRest: CGFloat?
    private var past: CGFloat

    /// The bar's gap between a button and what is beside it.
    private static let gap: CGFloat = 12

    /// `trailing` is how wide the last button is, nil with none, and `roomAtRest` how wide the row
    /// is when the day shows, for while the last button is wider. `isLast` puts the day where the
    /// last button is, for one that doesn't show.
    public init(
        screenWidth: CGFloat,
        trailing: CGFloat?,
        roomAtRest: CGFloat? = nil,
        isLast: Bool = false,
    ) {
        self.screenWidth = screenWidth
        self.trailing = trailing
        self.roomAtRest = roomAtRest
        past = isLast ? Touch.minimum + Self.gap : 0
    }

    public var animatableData: CGFloat {
        get { past }
        set { past = newValue }
    }

    public func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) -> CGSize {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let width = proposal.width ?? ideal
        let room = ProposedViewSize(width: width, height: proposal.height)
        return CGSize(
            width: width,
            height: subviews.map { $0.sizeThatFits(room).height }.max() ?? 0,
        )
    }

    public func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let room = ProposedViewSize(bounds.size)
        if let name = subviews.first {
            let slack = max(0, (bounds.width - name.sizeThatFits(room).width) / 2)
            name.place(
                at: CGPoint(
                    x: bounds.midX + Self.shift(offCenter(bounds.width), slack: slack),
                    y: bounds.midY,
                ),
                anchor: .center,
                proposal: room,
            )
        }
        for day in subviews.dropFirst() {
            // Once the room has narrowed: the button's own width is known a frame before it is
            // drawn at it, and the day jumped for that frame.
            let hasGrown = bounds.width < (roomAtRest ?? 0) - 1
            let grown = hasGrown ? max(0, (trailing ?? 0) - Touch.minimum) : 0
            day.place(
                at: CGPoint(x: bounds.maxX + grown + past, y: bounds.midY),
                anchor: .trailing,
                proposal: room,
            )
        }
    }

    /// From the room's middle to the screen's.
    private func offCenter(_ room: CGFloat) -> CGFloat {
        let end = screenWidth - Spacing.md - (trailing.map { $0 + Self.gap } ?? 0)
        return screenWidth / 2 - (end - room / 2)
    }

    /// As far toward `wanted` as `slack` lets it.
    static func shift(_ wanted: CGFloat, slack: CGFloat) -> CGFloat {
        min(max(wanted, -slack), slack)
    }
}
