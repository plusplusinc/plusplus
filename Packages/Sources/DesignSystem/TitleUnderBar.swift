import SwiftUI

extension View {
    /// On a screen's large title, in its scroll view: keeps `isUnderBar` to whether the title has
    /// scrolled out of sight under the bar, for its small copy to show there. A short fade, so the
    /// small title has gone by the time the large one is out from under the bar.
    public func marksTitle(underBar isUnderBar: Binding<Bool>) -> some View {
        modifier(TitleUnderBar(isUnderBar: isUnderBar))
    }
}

/// `marksTitle(underBar:)`. As a screen first lays out, its scroll view is 0 high for a pass, so
/// the first report says the title is out of sight, and the next, 15 to 90 ms on, that it is in
/// sight. Taken, the first showed the small title at launch, fading as the next came, and ran the
/// workout screen again in that frame, which SwiftUI logged as a fault per row (`rowSwipe`). So no
/// report is taken until the scroll view has a height. Not until the title has been in sight: a
/// relaunch into a workout can open scrolled to its current exercise.
private struct TitleUnderBar: ViewModifier {
    /// Whether the scroll view has a height. Not observed: read only as a report comes, so its
    /// write as the screen lays out runs nothing again.
    private final class Laid {
        var isOut = false
    }

    @Binding var isUnderBar: Bool
    @State private var laid = Laid()

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: Bool.self) { title in
                (title.bounds(of: .scrollView)?.height ?? 0) > 0
            } action: { laid.isOut = $0 }
            .onScrollVisibilityChange(threshold: 0.01) { isVisible in
                guard laid.isOut else { return }
                withAnimation(.fade) {
                    isUnderBar = !isVisible
                }
            }
    }
}
