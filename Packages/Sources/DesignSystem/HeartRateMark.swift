import SwiftUI

/// Marks the words of the row whose exercise a `HeartRateScroll`'s chart has lit, so the two are
/// seen to be one: a fill from edge to edge of the screen, the drawer's own for the place showing,
/// fading from row to row as the lit exercise changes. It takes no room. With Increase Contrast
/// on it is lined above and below, as its fill is a step under 3:1 from the screen; with Reduce
/// Motion it changes at once.
private struct HeartRateMark: ViewModifier {
    let id: String

    @Environment(HeartRateLink.self) private var link: HeartRateLink?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isLit = link?.lit == id
        content.background {
            HeartRateMarkFill()
                .opacity(isLit ? 1 : 0)
                .animation(reduceMotion ? nil : .fade, value: isLit)
        }
    }
}

/// The mark itself, out past the page's sides to the screen's edges.
struct HeartRateMarkFill: View {
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Rectangle()
            .fill(.pp(.selectionFill))
            .overlay {
                if contrast == .increased {
                    VStack {
                        line
                        Spacer(minLength: 0)
                        line
                    }
                }
            }
            .padding(.horizontal, -Spacing.md)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var line: some View {
        Rectangle()
            .fill(.pp(.rail))
            .frame(height: 1.5)
    }
}

extension View {
    /// This is the part of the exercise `id`'s row that says which it is, marked while the
    /// `HeartRateScroll`'s chart has that exercise lit.
    public func heartRateMark(_ id: String) -> some View {
        modifier(HeartRateMark(id: id))
    }
}
