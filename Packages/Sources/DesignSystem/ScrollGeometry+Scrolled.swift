import SwiftUI

extension ScrollGeometry {
    /// How far the content is scrolled, as `ScrollPosition.scrollTo(y:)` counts: from the
    /// content's top, not from above the top inset, where `contentOffset` counts from.
    public var scrolledY: CGFloat {
        contentOffset.y + contentInsets.top
    }

    /// The furthest `scrollTo(y:)` goes: the content's end at the bottom of the container, the
    /// area between the bars.
    public var endY: CGFloat {
        ScrollExtent(self).endY
    }
}

/// The part of a vertical list's scroll geometry that a scroll to a `scrollTo(y:)` value reads:
/// how tall the content and the area between the bars are, and how far it is scrolled. What to
/// react to in place of the whole `ScrollGeometry`, whose insets and visible rect change on
/// their own: pushed under a bar and over a `safeAreaBar`, a list's geometry is laid out several
/// times in the push's first frame, the bars' room leaving the container and then the insets
/// growing to it. A reaction to the whole geometry is called for each pass, which SwiftUI logs as
/// an `OnScrollGeometryChange` fault; only the container's change reaches this.
public struct ScrollExtent: Equatable, Sendable {
    public var contentHeight: CGFloat
    public var containerHeight: CGFloat
    /// As `ScrollGeometry.scrolledY` counts.
    public var scrolledY: CGFloat

    public init(_ geometry: ScrollGeometry) {
        contentHeight = geometry.contentSize.height
        containerHeight = geometry.containerSize.height
        scrolledY = geometry.scrolledY
    }

    /// An extent from its lengths, as a test draws one.
    init(contentHeight: CGFloat, containerHeight: CGFloat, scrolledY: CGFloat) {
        self.contentHeight = contentHeight
        self.containerHeight = containerHeight
        self.scrolledY = scrolledY
    }

    /// The furthest `scrollTo(y:)` goes, as `ScrollGeometry.endY` says.
    public var endY: CGFloat {
        max(contentHeight - containerHeight, 0)
    }

    /// How far apart two lengths can be and count as the same: a scroll view lays out and rests
    /// on fractions of a point.
    static let slack: CGFloat = 1

    /// Whether the content is taller than the container, so it scrolls.
    public var overflows: Bool {
        contentHeight > containerHeight + Self.slack
    }

    /// How much of the content is above what shows, never less than none.
    public var contentAbove: CGFloat {
        max(0, scrolledY)
    }

    /// How much of the content is below what shows, never less than none.
    public var contentBelow: CGFloat {
        max(0, contentHeight - containerHeight - scrolledY)
    }

    /// Whether the content's end is in sight.
    public var isAtEnd: Bool {
        contentHeight - containerHeight - scrolledY <= Self.slack
    }

    /// The scroll nearest this one that shows the content from `top` to `bottom` whole, as far as
    /// the content reaches now: its top where it is taller than the container.
    public func scrolledY(showing top: CGFloat, to bottom: CGFloat) -> CGFloat {
        let nearest = min(max(scrolledY, bottom - containerHeight), top)
        return min(max(nearest, 0), endY)
    }

    /// Whether the content is pulled down past its top, overflowing or not: Routine's list
    /// bounces either way.
    public var isPulledPastTop: Bool {
        scrolledY < -Self.slack
    }

    /// Whether the content is pulled up past its end, overflowing or not.
    public var isPulledPastEnd: Bool {
        scrolledY - endY > Self.slack
    }
}
