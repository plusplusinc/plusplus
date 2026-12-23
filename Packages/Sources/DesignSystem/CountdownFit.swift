import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// A wait's countdown in the figures' place, drawn by `content` at a size, in its figure's box
/// for that size (`figureBox(size:)`). At the accessibility sizes, the size the longest time it
/// starts at, `seconds`, fits in the room its column has short of the floating button, where
/// the button's place measures it (`floatingButtonLeading`), so every digit stays clear of the +
/// and the box, trimmed for the size drawn, keeps "Rest" over it as far off as over a full-size
/// count and its left edge on the column's; never past `size`. At other sizes, `size`.
struct CountdownFit<Content: View>: View {
    let size: CGFloat
    let seconds: Int
    @ViewBuilder let content: (CGFloat) -> Content

    @Environment(\.floatingButtonLeading) private var floatingLeading
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale
    /// The countdown's leading edge in the window: read, unlike its width, from where it starts,
    /// which the size it is drawn at cannot move, so the fit settles in one pass.
    @State private var start: CGFloat?

    var body: some View {
        let fitted = fitted
        content(fitted)
            .figureBox(size: fitted)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: {
                start = $0
            }
    }

    private var fitted: CGFloat {
        guard dynamicTypeSize.isAccessibilitySize, let start, let floatingLeading else {
            return size
        }
        let room = floatingLeading - Spacing.xs - start
        let natural = Self.width(RestBlock.text(Double(seconds), locale: locale), size: size)
        guard natural > room, room > 0 else { return size }
        return max(size * room / natural, size * Self.leastScale)
    }

    /// The least a countdown shrinks to; past it, its own `minimumScaleFactor` takes over.
    static var leastScale: CGFloat {
        0.4
    }

    /// `text`'s width in the countdown's font at `size`, less the side bearing its box takes off.
    private static func width(_ text: String, size: CGFloat) -> CGFloat {
        #if canImport(UIKit)
        let font = UIFont.monospacedSystemFont(ofSize: size, weight: .bold)
        let width = (text as NSString).size(withAttributes: [.font: font]).width
        return width - size * CurrentFigure.bearing
        #else
        return 0
        #endif
    }
}
