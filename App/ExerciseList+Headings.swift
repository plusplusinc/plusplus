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

    /// Whether the keyboard is up, from its start up to the end of its way down: the index fits
    /// itself to the list's room, which follows the keyboard, and shown meanwhile it squashed to
    /// a third of its height and grew back.
    func readsKeyboard(isUp: Binding<Bool>) -> some View {
        onReceive(NotificationCenter.default.publisher(
            for: UIResponder.keyboardWillShowNotification,
        )) { _ in
            isUp.wrappedValue = true
        }
        .onReceive(NotificationCenter.default.publisher(
            for: UIResponder.keyboardDidHideNotification,
        )) { _ in
            isUp.wrappedValue = false
        }
    }

    /// The ground and the top bar of a list someone searches and filters, Add exercise's and Add
    /// to progression's, telling `top` whether it is scrolled. On the container the list is
    /// replaced in, not on the list, or the bar is replaced with it.
    func listUnderBar(top: ListTop, @ViewBuilder bar: () -> some View) -> some View {
        listStyle(.plain)
            .scrollContentBackground(.hidden)
            // Behind the whole screen, not the list's frame: the list gives the keyboard its room
            // and takes it back more slowly than the keyboard leaves, and the window's black
            // showed in between.
            .containerBackground(Color.pp(.background), for: .navigation)
            .onScrollGeometryChange(for: Bool.self) {
                // Past a pixel's rounding.
                $0.contentOffset.y + $0.contentInsets.top > 1
            } action: { top.isScrolled = $1 }
            .headerGround()
            .safeAreaBar(edge: .top, content: bar)
    }
}

/// Whether the list is scrolled from its top, and how many searches have put it back there. Not
/// observed: a scroll draws nothing from it, and a reset goes with the search's own change.
final class ListTop {
    var isScrolled = false
    private(set) var resets = 0

    /// Puts a scrolled list back at its top.
    func reset() {
        guard isScrolled else { return }
        isScrolled = false
        resets += 1
    }
}

/// The letter over the exercises whose names start with it.
struct LetterHeading: View {
    let letter: String

    var body: some View {
        Text(letter)
            .font(.ppRowDetail)
            .fontWeight(.semibold)
            .foregroundStyle(.pp(.textSecondary))
            .modifier(PinnedHeading())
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
