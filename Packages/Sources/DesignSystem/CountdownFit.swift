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
        let fit = fit
        // Drawn in its font at `size`, held to the room, where its own `minimumScaleFactor`
        // shrinks it: a font set smaller here reads, to the accessibility audit, as text that
        // does not follow the text size.
        content(size)
            // The bearing the box takes off is drawn in the frame, so the frame holds it too.
            .frame(
                maxWidth: fit.map { $0.room + $0.size * CurrentFigure.bearing },
                alignment: .leading,
            )
            .figureBox(size: fit?.size ?? size)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: {
                start = $0
            }
    }

    /// The room short of the button and the size the countdown shrinks to in it; nil where it
    /// fits at `size`.
    private var fit: (room: CGFloat, size: CGFloat)? {
        guard dynamicTypeSize.isAccessibilitySize, let start, let floatingLeading else {
            return nil
        }
        let room = floatingLeading - Spacing.xs - start
        let natural = Self.width(RestBlock.text(Double(seconds), locale: locale), size: size)
        guard natural > room, room > 0 else { return nil }
        return (room, max(size * room / natural, size * Self.leastScale))
    }

    /// The least a countdown shrinks to, its own `minimumScaleFactor`.
    static var leastScale: CGFloat {
        0.5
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
