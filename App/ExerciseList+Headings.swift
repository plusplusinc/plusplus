import DesignSystem
import SwiftUI

extension View {
    /// The section's letter in the index, or none. The index drops out with its labels; a
    /// change to `listSectionIndexVisibility` alone left it shown until the list's rows changed.
    @ViewBuilder
    func indexLabel(_ letter: String, isShown: Bool) -> some View {
        if isShown {
            sectionIndexLabel(Text(letter))
        } else {
            self
        }
    }
}

/// A heading's ground as it pins under the filters, the list's width, so the rows go under it as
/// they do under the filters and never show through its words.
struct PinnedHeading: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                Color.pp(.background)
                    .padding(.horizontal, -Spacing.xl)
                    .padding(.top, -Spacing.md)
                    .padding(.bottom, -Spacing.sm)
            }
    }
}
