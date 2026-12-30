import SwiftUI

/// The room around a chart's line, for the numbers trailing and what stands on its top and bottom.
struct HeartRateRoom: DynamicProperty {
    /// How wide three digits are, and how high one is with a little room.
    @ScaledMetric(relativeTo: .caption) private var digits: CGFloat = 24
    @ScaledMetric(relativeTo: .caption) var digit: CGFloat = 12

    var insets: EdgeInsets {
        let room = max(Spacing.sm, digit / 2)
        return EdgeInsets(top: room, leading: 0, bottom: room, trailing: digits + Spacing.sm)
    }
}

/// The chart's measures, in points: fixed, as a picture's are, whatever the text size.
nonisolated enum HeartRateMetrics {
    /// About a running workout's: the lowest a line is drawn (`HeartRateDrawn`).
    static let lowest: CGFloat = 56

    static let line: CGFloat = 2
    static let ring: CGFloat = 2
    /// A running workout's newest reading's dot's radius.
    static let newest: CGFloat = 4

    /// A dot's radius, smaller where there are many.
    static func dot(of count: Int) -> CGFloat {
        count > 12 ? 3.5 : 4.5
    }
}
