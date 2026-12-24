import SwiftUI

extension View {
    /// On a screen's large title, in its scroll view: keeps `isUnderBar` to whether the title has
    /// scrolled out of sight under the bar, for its small copy to show there. A short fade, so the
    /// small title has gone by the time the large one is out from under the bar.
    public func marksTitle(underBar isUnderBar: Binding<Bool>) -> some View {
        modifier(TitleUnderBar(isUnderBar: isUnderBar))
    }
}

/// `marksTitle(underBar:)`. As a screen first lays out, its scroll view is 0 high for a pass, and
/// the title is out of sight there. Taken, that showed the small title at launch, fading as the
/// scroll view got its height, and ran the workout screen again in that frame, which SwiftUI
/// logged as a fault per row (`rowSwipe`). So nothing is marked until it has a height. Waiting
/// until
/// the title has been in sight would never mark it where a screen opens scrolled past it, as a
/// relaunch into a workout can, on its current exercise.
private struct TitleUnderBar: ViewModifier {
    @Binding var isUnderBar: Bool

    func body(content: Content) -> some View {
        content.onGeometryChange(for: Bool.self) { title in
            guard let visible = title.bounds(of: .scrollView), visible.height > 0 else {
                return false
            }
            let shown = CGRect(origin: .zero, size: title.size).intersection(visible)
            return shown.height < title.size.height * 0.01
        } action: { isOut in
            withAnimation(.fade) {
                isUnderBar = isOut
            }
        }
    }
}
