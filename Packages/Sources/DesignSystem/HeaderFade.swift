import SwiftUI

extension View {
    /// What stays at the top over this scroll view, on its own ground above it: the content fades
    /// out into that ground as it goes under, a fade `Spacing.md` deep in the screen's own
    /// background, which comes in over as much scroll and goes as the content comes back. The one
    /// look of a fixed header, which `headerGround()` gives a navigation bar.
    public func fadesUnderHeader() -> some View {
        modifier(HeaderFade())
    }
}

private struct HeaderFade: ViewModifier {
    /// How far the content has scrolled under the header, held to `depth`, so it changes only
    /// near the top.
    @State private var under: CGFloat = 0

    /// How deep the fade is, and how far the content scrolls for it to show fully.
    private nonisolated static let depth = Spacing.md

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) {
                min(max(0, $0.scrolledY), Self.depth)
            } action: {
                under = $1
            }
            .overlay(alignment: .top) {
                LinearGradient(
                    colors: [.pp(.background), .pp(.background).opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom,
                )
                .frame(height: Self.depth)
                .opacity(Double(under / Self.depth))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
    }
}
