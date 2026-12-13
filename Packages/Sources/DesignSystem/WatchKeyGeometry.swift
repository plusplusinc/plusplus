import SwiftUI

/// A Watch page's key, as a screen's corners shape it: as wide as the page's words, as far from
/// the screen's bottom as from its sides, its bottom corners concentric with the screen's and its
/// top corners cut nearly square (`topRadius`). Two keys side by side split that one outline
/// (`WatchKeyPart`), each rounding only its own outer bottom corner.
public struct WatchKeyGeometry: Equatable, Sendable {
    /// A key's height: 56 where the screen's corners leave room, never under a tap target's 44.
    public static let heights: ClosedRange<CGFloat> = Touch.minimum ... 56
    /// The radius of a key's top corners, and of the corners where two keys meet.
    public static let topRadius: CGFloat = 13

    public let height: CGFloat
    /// From the screen's sides to the key.
    public let inset: CGFloat
    /// From the screen's bottom to the key: `inset`, so the bottom corners share the screen's
    /// centers; where the screen's corners are too tight to follow (`bottomRadius` no larger
    /// than `topRadius`, the 40 mm SE), `aboveDots`, leaving the page's middle the room.
    public let bottomInset: CGFloat
    /// The page dots' room, the screen's lowest 8 points.
    public static let pageDots: CGFloat = 8
    /// From the screen's bottom to a key that does not follow its corners: clear of the page
    /// dots by 2.
    public static let aboveDots: CGFloat = pageDots + 2
    /// The radius of the key's bottom outer corners: the screen's, less the key's inset, so the
    /// two curves share their centers; never under `topRadius`, so a small screen's key is not
    /// pinched at the foot.
    public let bottomRadius: CGFloat

    /// The key on a screen whose corners have `cornerRadius`, `inset` from its sides and bottom.
    /// Its height is the boards' 56 where the corners leave room above the page dots
    /// (`pageDots`) and comes down toward 44 where they do not, as the round key's did.
    public init(cornerRadius: CGFloat, inset: CGFloat) {
        height = min(
            max(2 * (cornerRadius - Self.pageDots), Self.heights.lowerBound),
            Self.heights.upperBound,
        )
        self.inset = inset
        let follows = cornerRadius - inset > Self.topRadius
        bottomRadius = follows ? cornerRadius - inset : Self.topRadius
        bottomInset = follows ? inset : Self.aboveDots
    }

    /// The corners of the whole key, or of one part of a split key.
    public func radii(_ part: WatchKeyPart) -> RectangleCornerRadii {
        let small = Self.topRadius
        return RectangleCornerRadii(
            topLeading: small,
            bottomLeading: part == .trailing ? small : bottomRadius,
            bottomTrailing: part == .leading ? small : bottomRadius,
            topTrailing: small,
        )
    }

    /// The outline of the whole key, or of one part of a split key.
    public func shape(_ part: WatchKeyPart) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(cornerRadii: radii(part), style: .continuous)
    }
}

/// Which of a key's outline a key takes: all of it, or the leading or trailing side of a key
/// split in two.
public enum WatchKeyPart: Sendable {
    case whole
    case leading
    case trailing
}
