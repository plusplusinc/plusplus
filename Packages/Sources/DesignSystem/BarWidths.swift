#if os(iOS)
import SwiftUI

/// What the bar's title and its trailing end (`BarEnd`) are laid out from, with the screen's own
/// width (`EnvironmentValues.screenWidth`).
public struct BarWidths {
    /// The leading button's. It starts at the width the screen opens with, since its first measure
    /// comes a layout late, when the day has already been given its room.
    public var leading: CGFloat
    /// The last button's, without the day.
    public var trailing: CGFloat = Touch.minimum
    public var day: CGFloat?

    public init(leading: CGFloat) {
        self.leading = leading
    }

    /// What the leading button leaves the day and what is after it, on a screen `screenWidth` wide.
    public func trailingRoom(on screenWidth: CGFloat) -> CGFloat {
        screenWidth - 2 * Spacing.md - leading - BarEnd.gap - BarEnd.glass
    }
}

extension EnvironmentValues {
    /// How wide the app's screen is, known before a screen in it first lays out. One that measured
    /// itself gave its bar a width of 0 first, and the day there, at its narrowest in no room,
    /// widened as the screen opened.
    @Entry public internal(set) var screenWidth: CGFloat = 0
}

extension View {
    /// Gives the screens within `screenWidth`. Goes at the app's root, which is laid out while the
    /// launch reads the store, before there is a screen.
    public func measuresScreenWidth() -> some View {
        modifier(ScreenWidth())
    }
}

private struct ScreenWidth: ViewModifier {
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .environment(\.screenWidth, width)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
    }
}
#endif
